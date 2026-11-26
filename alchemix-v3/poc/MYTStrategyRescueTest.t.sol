// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test, console2} from "forge-std/Test.sol";
import {MYTStrategy} from "../MYTStrategy.sol";
import {IMYTStrategy} from "../interfaces/IMYTStrategy.sol";

contract MockFalseERC20 {
    mapping(address => uint256) public balanceOf;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function transfer(address, uint256) external pure returns (bool) {
        return false;
    }
}

contract MYTStrategyRescueTest is Test {
    MYTStrategy internal strategy;
    MockFalseERC20 internal mockToken;

    address internal myt = makeAddr("myt");
    address internal owner = makeAddr("owner");
    address internal recipient = makeAddr("recipient");

    function setUp() public {
        mockToken = new MockFalseERC20();

        // Mock pemanggilan MYT.asset() jika diakses oleh _isProtectedToken()
        vm.mockCall(
            myt,
            abi.encodeWithSignature("asset()"),
            abi.encode(address(0x9999))
        );

        IMYTStrategy.StrategyParams memory params = IMYTStrategy.StrategyParams({
            owner: owner,
            name: "Test Strategy",
            protocol: "Test Protocol",
            riskClass: IMYTStrategy.RiskClass.LOW,
            cap: 1_000_000e18,
            globalCap: 10_000_000e18,
            estimatedYield: 500,
            additionalIncentives: false,
            slippageBPS: 100
        });

        strategy = new MYTStrategy(myt, params);

        // Kirim 100e18 token ke kontrak strategy
        mockToken.mint(address(strategy), 100e18);
    }

    function test_RescueTokensSilentFailureOnFalseReturn() public {
        uint256 rescueAmount = 50e18;
        uint256 strategyBalBefore = mockToken.balanceOf(address(strategy));
        uint256 recipientBalBefore = mockToken.balanceOf(recipient);

        // Owner memanggil rescueTokens; transaksi sukses dan event terpancar meski transfer() return false
        vm.prank(owner);
        strategy.rescueTokens(address(mockToken), recipient, rescueAmount);

        uint256 strategyBalAfter = mockToken.balanceOf(address(strategy));
        uint256 recipientBalAfter = mockToken.balanceOf(recipient);

        console2.log("Strategy balance before :", strategyBalBefore);
        console2.log("Strategy balance after  :", strategyBalAfter);
        console2.log("Recipient balance after :", recipientBalAfter);

        // Bukti silent failure: tidak ada revert, tetapi saldo tidak berpindah
        assertEq(recipientBalAfter, recipientBalBefore);
        assertEq(strategyBalAfter, strategyBalBefore);
    }
}
