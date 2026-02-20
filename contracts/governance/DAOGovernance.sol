// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IGovernance} from "../interfaces/IGovernance.sol";
import {ITreasury} from "../interfaces/ITreasury.sol";
import {VotingPowerCalculator} from "./VotingPowerCalculator.sol";

contract DAOGovernance is AccessControl, Pausable, ReentrancyGuard, IGovernance {
    bytes32 public constant PROPOSER_ROLE = keccak256("PROPOSER_ROLE");
    bytes32 public constant VOTER_ROLE = keccak256("VOTER_ROLE");
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE");

    uint16 public constant BPS_DENOMINATOR = 10_000;
    uint256 public constant GRACE_PERIOD = 7 days;

    uint256 public immutable votingDelay;
    uint256 public immutable votingPeriod;
    uint256 public immutable fastOperationalVotingPeriod;
    uint256 public immutable minProposerVotingPower;
    uint256 public immutable operationalFastTrackLimit;

    ITreasury public immutable treasury;
    VotingPowerCalculator public immutable calculator;

    struct Proposal {
        uint256 id;
        address proposer;
        ITreasury.ProposalType proposalType;
        address recipient;
        uint256 amount;
        string description;
        uint256 startBlock;
        uint256 endBlock;
        uint256 forVotes;
        uint256 againstVotes;
        uint256 abstainVotes;
        uint256 eta;
        bool queued;
        bool executed;
        bool canceled;
    }

    struct Receipt {
        bool hasVoted;
        uint8 support;
        uint256 votes;
    }

    struct Rule {
        uint16 approvalBps;
        uint16 quorumBps;
        uint64 timelockSeconds;
    }

    uint256 public proposalCount;
    uint256 public totalBaseVotingPower;

    mapping(address => uint256) public memberStake;
    mapping(uint256 => Proposal) private proposals;
    mapping(uint256 => mapping(address => Receipt)) public receipts;

    mapping(uint256 => mapping(address => address)) public delegationForProposal;
    mapping(uint256 => mapping(address => uint256)) public delegatedWeightByProposal;

    mapping(ITreasury.ProposalType => Rule) public proposalRules;

    event Deposited(address indexed member, uint256 amount, uint256 newStake);
    event ProposalCreated(
        uint256 indexed proposalId,
        address indexed proposer,
        ITreasury.ProposalType indexed proposalType,
        uint256 amount,
        address recipient,
        string description,
        uint256 startBlock,
        uint256 endBlock
    );
    event VoteCast(uint256 indexed proposalId, address indexed voter, uint8 support, uint256 weight);
    event DelegationChanged(
        uint256 indexed proposalId,
        address indexed delegator,
        address indexed fromDelegate,
        address toDelegate,
        uint256 weight
    );
    event ProposalQueued(uint256 indexed proposalId, uint256 eta);
    event ProposalExecuted(uint256 indexed proposalId);
    event ProposalCanceled(uint256 indexed proposalId);

    error InvalidSupportValue();
    error InvalidRecipient();
    error InvalidAmount();
    error InvalidProposal();
    error ProposalCreationInsufficientPower();
    error VotingNotActive();
    error AlreadyVoted();
    error NoVotingPower();
    error DelegatedAwayCannotVote();
    error InvalidState();
    error TimelockNotExpired();
    error TimelockExpired();
    error InsufficientCategoryFunds();
    error DelegateAlreadyVoted();
    error DelegationLoop();

    /**
     * @notice Initializes the DAO governance contract.
     */
    constructor(
        address admin,
        address treasuryAddress,
        uint256 votingDelayBlocks,
        uint256 votingPeriodBlocks,
        uint256 fastOperationalVotingBlocks,
        uint256 minProposerPower,
        uint256 operationalFastTrackWei
    ) {
        treasury = ITreasury(treasuryAddress);
        calculator = new VotingPowerCalculator();

        votingDelay = votingDelayBlocks;
        votingPeriod = votingPeriodBlocks;
        fastOperationalVotingPeriod = fastOperationalVotingBlocks;
        minProposerVotingPower = minProposerPower;
        operationalFastTrackLimit = operationalFastTrackWei;

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(EXECUTOR_ROLE, admin);
        _grantRole(GUARDIAN_ROLE, admin);

        proposalRules[ITreasury.ProposalType.HighConviction] = Rule({
            approvalBps: 6000,
            quorumBps: 4000,
            timelockSeconds: uint64(7 days)
        });
        proposalRules[ITreasury.ProposalType.Experimental] = Rule({
            approvalBps: 5000,
            quorumBps: 2500,
            timelockSeconds: uint64(3 days)
        });
        proposalRules[ITreasury.ProposalType.Operational] = Rule({
            approvalBps: 5000,
            quorumBps: 1500,
            timelockSeconds: uint64(1 days)
        });
    }

    receive() external payable {
        revert("Use deposit()");
    }

    /**
     * @notice Deposit ETH and gain weighted governance power.
     */
    function deposit() external payable whenNotPaused {
        if (msg.value == 0) revert InvalidAmount();

        uint256 previousStake = memberStake[msg.sender];
        uint256 newStake = previousStake + msg.value;
        memberStake[msg.sender] = newStake;

        uint256 previousPower = calculator.calculateVotingPower(previousStake);
        uint256 newPower = calculator.calculateVotingPower(newStake);
        totalBaseVotingPower = totalBaseVotingPower + (newPower - previousPower);

        if (!hasRole(VOTER_ROLE, msg.sender)) {
            _grantRole(VOTER_ROLE, msg.sender);
        }
        if (newPower >= minProposerVotingPower && !hasRole(PROPOSER_ROLE, msg.sender)) {
            _grantRole(PROPOSER_ROLE, msg.sender);
        }

        treasury.deposit{value: msg.value}();
        emit Deposited(msg.sender, msg.value, newStake);
    }

    /**
     * @notice Get current weighted voting power from stake.
     */
    function getVotingPower(address member) public view returns (uint256) {
        return calculator.calculateVotingPower(memberStake[member]);
    }

    /**
     * @notice Create a new investment proposal.
     */
    function propose(
        ITreasury.ProposalType proposalType,
        address recipient,
        uint256 amount,
        string calldata description
    ) external whenNotPaused onlyRole(PROPOSER_ROLE) returns (uint256 proposalId) {
        if (recipient == address(0)) revert InvalidRecipient();
        if (amount == 0) revert InvalidAmount();

        uint256 proposerPower = getVotingPower(msg.sender);
        if (proposerPower < minProposerVotingPower) revert ProposalCreationInsufficientPower();
        if (treasury.availableForType(proposalType) < amount) revert InsufficientCategoryFunds();

        proposalId = ++proposalCount;
        Proposal storage proposal = proposals[proposalId];
        proposal.id = proposalId;
        proposal.proposer = msg.sender;
        proposal.proposalType = proposalType;
        proposal.recipient = recipient;
        proposal.amount = amount;
        proposal.description = description;
        proposal.startBlock = block.number + votingDelay;

        uint256 configuredVotingPeriod = votingPeriod;
        if (proposalType == ITreasury.ProposalType.Operational && amount <= operationalFastTrackLimit) {
            configuredVotingPeriod = fastOperationalVotingPeriod;
        }
        proposal.endBlock = proposal.startBlock + configuredVotingPeriod;

        emit ProposalCreated(
            proposalId,
            msg.sender,
            proposalType,
            amount,
            recipient,
            description,
            proposal.startBlock,
            proposal.endBlock
        );
    }

    /**
     * @notice Cast vote on an active proposal.
     */
    function castVote(uint256 proposalId, uint8 support) external whenNotPaused onlyRole(VOTER_ROLE) {
        if (support > 2) revert InvalidSupportValue();
        if (getProposalState(proposalId) != ProposalState.Active) revert VotingNotActive();

        Proposal storage proposal = proposals[proposalId];
        Receipt storage receipt = receipts[proposalId][msg.sender];
        if (receipt.hasVoted) revert AlreadyVoted();

        if (delegationForProposal[proposalId][msg.sender] != address(0)) {
            revert DelegatedAwayCannotVote();
        }

        uint256 votes = getVotingPower(msg.sender) + delegatedWeightByProposal[proposalId][msg.sender];
        if (votes == 0) revert NoVotingPower();

        receipt.hasVoted = true;
        receipt.support = support;
        receipt.votes = votes;

        if (support == 0) {
            proposal.againstVotes += votes;
        } else if (support == 1) {
            proposal.forVotes += votes;
        } else {
            proposal.abstainVotes += votes;
        }

        emit VoteCast(proposalId, msg.sender, support, votes);
    }

    /**
     * @notice Delegate vote weight for a specific proposal. Use address(0) to revoke.
     */
    function delegate(uint256 proposalId, address delegatee) external whenNotPaused onlyRole(VOTER_ROLE) {
        if (getProposalState(proposalId) != ProposalState.Active) revert VotingNotActive();
        if (receipts[proposalId][msg.sender].hasVoted) revert AlreadyVoted();

        address currentDelegate = delegationForProposal[proposalId][msg.sender];
        if (currentDelegate != address(0) && receipts[proposalId][currentDelegate].hasVoted) {
            revert DelegateAlreadyVoted();
        }
        if (delegatee != address(0)) {
            if (delegatee == msg.sender) revert DelegationLoop();
            if (receipts[proposalId][delegatee].hasVoted) revert DelegateAlreadyVoted();
            _ensureNoDelegationLoop(proposalId, msg.sender, delegatee);
        }

        uint256 weight = getVotingPower(msg.sender);

        if (currentDelegate != address(0)) {
            delegatedWeightByProposal[proposalId][currentDelegate] -= weight;
        }
        delegationForProposal[proposalId][msg.sender] = delegatee;
        if (delegatee != address(0)) {
            delegatedWeightByProposal[proposalId][delegatee] += weight;
        }

        emit DelegationChanged(proposalId, msg.sender, currentDelegate, delegatee, weight);
    }

    /**
     * @notice Queue a successful proposal into timelock.
     */
    function queue(uint256 proposalId) external whenNotPaused {
        Proposal storage proposal = proposals[proposalId];
        if (proposal.id == 0) revert InvalidProposal();
        if (proposal.queued || proposal.executed || proposal.canceled) revert InvalidState();
        if (getProposalState(proposalId) != ProposalState.Succeeded) revert InvalidState();

        Rule memory rule = proposalRules[proposal.proposalType];
        proposal.eta = block.timestamp + rule.timelockSeconds;
        proposal.queued = true;

        emit ProposalQueued(proposalId, proposal.eta);
    }

    /**
     * @notice Execute a queued proposal after timelock.
     */
    function execute(uint256 proposalId)
        external
        whenNotPaused
        nonReentrant
        onlyRole(EXECUTOR_ROLE)
    {
        Proposal storage proposal = proposals[proposalId];
        if (!proposal.queued || proposal.executed || proposal.canceled) revert InvalidState();
        if (block.timestamp < proposal.eta) revert TimelockNotExpired();
        if (block.timestamp > proposal.eta + GRACE_PERIOD) revert TimelockExpired();

        proposal.executed = true;

        treasury.executeTransfer(proposal.id, proposal.proposalType, proposal.recipient, proposal.amount);
        emit ProposalExecuted(proposalId);
    }

    /**
     * @notice Guardian cancellation for queued proposals.
     */
    function cancel(uint256 proposalId) external onlyRole(GUARDIAN_ROLE) {
        Proposal storage proposal = proposals[proposalId];
        if (!proposal.queued || proposal.executed || proposal.canceled) revert InvalidState();
        proposal.canceled = true;
        emit ProposalCanceled(proposalId);
    }

    /**
     * @notice Pause governance actions in emergencies.
     */
    function pause() external onlyRole(GUARDIAN_ROLE) {
        _pause();
    }

    /**
     * @notice Unpause governance actions after incident handling.
     */
    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    /**
     * @notice Query the current state of a proposal.
     */
    function getProposalState(uint256 proposalId) public view returns (ProposalState) {
        Proposal storage proposal = proposals[proposalId];
        if (proposal.id == 0) revert InvalidProposal();

        if (proposal.canceled) {
            return ProposalState.Canceled;
        }
        if (proposal.executed) {
            return ProposalState.Executed;
        }
        if (proposal.queued) {
            if (block.timestamp > proposal.eta + GRACE_PERIOD) {
                return ProposalState.Expired;
            }
            return ProposalState.Queued;
        }
        if (block.number < proposal.startBlock) {
            return ProposalState.Pending;
        }
        if (block.number <= proposal.endBlock) {
            return ProposalState.Active;
        }

        bool quorumReached = _quorumReached(proposal);
        bool approvalReached = _approvalReached(proposal);

        if (!quorumReached || !approvalReached) {
            return ProposalState.Defeated;
        }

        return ProposalState.Succeeded;
    }

    /**
     * @notice Returns full proposal details.
     */
    function getProposal(uint256 proposalId) external view returns (ProposalView memory) {
        Proposal storage proposal = proposals[proposalId];
        if (proposal.id == 0) revert InvalidProposal();

        return ProposalView({
            id: proposal.id,
            proposer: proposal.proposer,
            proposalType: proposal.proposalType,
            recipient: proposal.recipient,
            amount: proposal.amount,
            description: proposal.description,
            startBlock: proposal.startBlock,
            endBlock: proposal.endBlock,
            forVotes: proposal.forVotes,
            againstVotes: proposal.againstVotes,
            abstainVotes: proposal.abstainVotes,
            eta: proposal.eta,
            queued: proposal.queued,
            executed: proposal.executed,
            canceled: proposal.canceled
        });
    }

    function _quorumReached(Proposal storage proposal) internal view returns (bool) {
        uint256 participation = proposal.forVotes + proposal.againstVotes + proposal.abstainVotes;
        Rule memory rule = proposalRules[proposal.proposalType];

        if (totalBaseVotingPower == 0) {
            return false;
        }
        return participation * BPS_DENOMINATOR >= totalBaseVotingPower * rule.quorumBps;
    }

    function _approvalReached(Proposal storage proposal) internal view returns (bool) {
        uint256 totalCast = proposal.forVotes + proposal.againstVotes + proposal.abstainVotes;
        if (totalCast == 0) {
            return false;
        }
        if (proposal.forVotes <= proposal.againstVotes) {
            return false;
        }

        Rule memory rule = proposalRules[proposal.proposalType];
        return proposal.forVotes * BPS_DENOMINATOR >= totalCast * rule.approvalBps;
    }

    function _ensureNoDelegationLoop(uint256 proposalId, address delegator, address delegatee) internal view {
        address cursor = delegatee;
        while (cursor != address(0)) {
            if (cursor == delegator) revert DelegationLoop();
            cursor = delegationForProposal[proposalId][cursor];
        }
    }
}