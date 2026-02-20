// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ITreasury} from "./ITreasury.sol";

interface IGovernance {
    enum ProposalState {
        Pending,
        Active,
        Defeated,
        Succeeded,
        Queued,
        Executed,
        Canceled,
        Expired
    }

    struct ProposalView {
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

    function deposit() external payable;

    function propose(
        ITreasury.ProposalType proposalType,
        address recipient,
        uint256 amount,
        string calldata description
    ) external returns (uint256 proposalId);

    function castVote(uint256 proposalId, uint8 support) external;

    function delegate(uint256 proposalId, address delegatee) external;

    function queue(uint256 proposalId) external;

    function execute(uint256 proposalId) external;

    function cancel(uint256 proposalId) external;

    function getVotingPower(address member) external view returns (uint256);

    function getProposalState(uint256 proposalId) external view returns (ProposalState);

    function getProposal(uint256 proposalId) external view returns (ProposalView memory);
}