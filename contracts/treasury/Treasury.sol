// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {ITreasury} from "../interfaces/ITreasury.sol";

contract Treasury is AccessControl, ITreasury {
    bytes32 public constant GOVERNANCE_ROLE = keccak256("GOVERNANCE_ROLE");

    uint16 public constant BPS_DENOMINATOR = 10_000;

    struct Allocation {
        uint16 shareBps;
        uint256 spent;
    }

    mapping(ProposalType => Allocation) public allocations;

    uint256 public totalDeposited;

    event TreasuryFunded(address indexed from, uint256 amount);
    event FundsTransferred(
        uint256 indexed proposalId,
        ProposalType indexed proposalType,
        address indexed recipient,
        uint256 amount
    );

    error InvalidShareConfiguration();
    error InsufficientCategoryFunds();
    error InsufficientTreasuryBalance();
    error ZeroAmount();
    error ZeroAddressRecipient();

    constructor(address admin) {
        _grantRole(DEFAULT_ADMIN_ROLE, admin);

        allocations[ProposalType.HighConviction] = Allocation({shareBps: 6000, spent: 0});
        allocations[ProposalType.Experimental] = Allocation({shareBps: 3000, spent: 0});
        allocations[ProposalType.Operational] = Allocation({shareBps: 1000, spent: 0});

        if (
            allocations[ProposalType.HighConviction].shareBps + allocations[ProposalType.Experimental].shareBps
                + allocations[ProposalType.Operational].shareBps != BPS_DENOMINATOR
        ) {
            revert InvalidShareConfiguration();
        }
    }

    /**
     * @notice Deposits ETH into treasury reserves.
     */
    function deposit() external payable {
        if (msg.value == 0) revert ZeroAmount();
        totalDeposited += msg.value;
        emit TreasuryFunded(msg.sender, msg.value);
    }

    /**
     * @notice Returns currently available amount for a proposal category.
     */
    function availableForType(ProposalType proposalType) public view returns (uint256) {
        Allocation memory allocation = allocations[proposalType];
        uint256 allocated = (totalDeposited * allocation.shareBps) / BPS_DENOMINATOR;
        if (allocated <= allocation.spent) return 0;
        return allocated - allocation.spent;
    }

    /**
     * @notice Executes a governance-approved treasury transfer.
     */
    function executeTransfer(
        uint256 proposalId,
        ProposalType proposalType,
        address recipient,
        uint256 amount
    ) external onlyRole(GOVERNANCE_ROLE) {
        if (recipient == address(0)) revert ZeroAddressRecipient();
        if (amount == 0) revert ZeroAmount();

        uint256 available = availableForType(proposalType);
        if (available < amount) revert InsufficientCategoryFunds();
        if (address(this).balance < amount) revert InsufficientTreasuryBalance();

        allocations[proposalType].spent += amount;

        (bool success,) = recipient.call{value: amount}("");
        require(success, "Treasury: transfer failed");

        emit FundsTransferred(proposalId, proposalType, recipient, amount);
    }

    function totalBalance() external view returns (uint256) {
        return address(this).balance;
    }
}