// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface ITreasury {
    enum ProposalType {
        HighConviction,
        Experimental,
        Operational
    }

    function deposit() external payable;

    function availableForType(ProposalType proposalType) external view returns (uint256);

    function executeTransfer(
        uint256 proposalId,
        ProposalType proposalType,
        address recipient,
        uint256 amount
    ) external;

    function totalBalance() external view returns (uint256);
}