// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

contract VotingPowerCalculator {
    /**
     * @notice Computes weighted voting power using square-root weighting.
     * @param stakeAmount Member stake in wei.
     * @return power Weighted voting power.
     */
    function calculateVotingPower(uint256 stakeAmount) public pure returns (uint256 power) {
        return Math.sqrt(stakeAmount);
    }
}