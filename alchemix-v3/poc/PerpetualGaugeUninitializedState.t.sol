// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";
import {PerpetualGauge} from "../src/PerpetualGauge.sol";

contract PerpetualGaugeUninitializedStateTest is Test {
    PerpetualGauge internal gauge;

    uint256 internal constant YT_ID = 1;
    uint256 internal constant STRATEGY_ID = 101;

    function setUp() public {
        gauge = new PerpetualGauge(
            makeAddr("stratClassifier"),
            makeAddr("allocatorProxy"),
            makeAddr("votingToken")
        );
    }

    /// @notice Proves [L-02]: registerNewStrategy() leaves strategyList[ytId] empty due to unimplemented TODO
    function test_StrategyListRemainsEmptyAfterRegistration() public {
        gauge.registerNewStrategy(YT_ID, STRATEGY_ID);

        // Accessing index 0 reverts with Panic(0x32) (array out-of-bounds) because strategyList[YT_ID].length == 0
        vm.expectRevert();
        gauge.strategyList(YT_ID, 0);
    }

    /// @notice Proves [L-02]: getCurrentAllocations returns empty arrays and executeAllocation reverts
    function test_GetCurrentAllocationsReturnsEmptyAndBlocksExecution() public {
        gauge.registerNewStrategy(YT_ID, STRATEGY_ID);

        (uint256[] memory strategyIds, uint256[] memory normalizedWeights) = gauge.getCurrentAllocations(YT_ID);

        console2.log("Returned strategyIds length      :", strategyIds.length);
        console2.log("Returned normalizedWeights length:", normalizedWeights.length);

        assertEq(strategyIds.length, 0, "Expected empty strategyIds array");
        assertEq(normalizedWeights.length, 0, "Expected empty normalizedWeights array");

        // Downstream impact: executeAllocation permanently reverts with "No allocations"
        vm.expectRevert(bytes("No allocations"));
        gauge.executeAllocation(YT_ID, 100 ether);
    }
}