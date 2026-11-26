# Security Audit Report: Alchemix v3

## [L-01] Unchecked Return Value of ERC20 Transfer in `MYTStrategy.sol` Leads to Silent Failures and Misleading Events

**Severity:** Low / QA  
**Target:** Alchemix v3  
**Contract:** `src/MYTStrategy.sol`  
**Function:** `rescueTokens(address, address, uint256)`  
**Methodology:** Slither Static Analysis, Manual Review, Foundry PoC  

### Description
The `rescueTokens` function in `src/MYTStrategy.sol` executes a standard ERC20 `transfer` to move tokens to a specified recipient without verifying the boolean return value, and immediately emits `TokensRescued(token, to, amount)`.

While standard ERC20 tokens revert on failure, non-standard ERC20 implementations return `false` instead of reverting when a transfer fails (e.g., due to paused contracts or blacklists). Ignoring the return value causes a silent failure: the transaction succeeds and emits `TokensRescued`, even though no tokens were transferred. Notably, `MYTStrategy.sol` already imports `SafeERC20` (line 9) and uses `SafeERC20.safeTransfer` in `allocate` (line 175), making `rescueTokens` inconsistent with the rest of the contract.

### Vulnerability Details
Located in `src/MYTStrategy.sol` (lines 184–191):

```solidity
function rescueTokens(address token, address to, uint256 amount) external onlyOwner {
    require(to != address(0), "Invalid recipient");
    require(!_isProtectedToken(token), "Protected token");
    uint256 balance = IERC20(token).balanceOf(address(this));
    require(amount <= balance, "Insufficient balance");
    // [VULNERABLE CODE] Return value is ignored before emitting event
    IERC20(token).transfer(to, amount);
    emit TokensRescued(token, to, amount);
}
```

### Impact
- **Operational Risk:** Administrators may falsely assume a token rescue succeeded when tokens remain stuck in the contract.
- **Off-Chain Inconsistency:** Indexers and monitoring tools listening to `TokensRescued` will log a successful transfer despite unchanged on-chain balances.

### Proof of Concept
Full runnable Foundry test: [`poc/MYTStrategyRescueTest.t.sol`](./poc/MYTStrategyRescueTest.t.sol)

Run with:
```bash
forge test --match-path src/test/MYTStrategyRescueTest.t.sol -vvvv
```

```solidity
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
        mockToken.mint(address(strategy), 100e18);
    }

    function test_RescueTokensSilentFailureOnFalseReturn() public {
        uint256 rescueAmount = 50e18;
        uint256 strategyBalBefore = mockToken.balanceOf(address(strategy));
        uint256 recipientBalBefore = mockToken.balanceOf(recipient);

        vm.prank(owner);
        strategy.rescueTokens(address(mockToken), recipient, rescueAmount);

        uint256 strategyBalAfter = mockToken.balanceOf(address(strategy));
        uint256 recipientBalAfter = mockToken.balanceOf(recipient);

        console2.log("Strategy balance before :", strategyBalBefore);
        console2.log("Strategy balance after  :", strategyBalAfter);
        console2.log("Recipient balance after :", recipientBalAfter);

        assertEq(recipientBalAfter, recipientBalBefore);
        assertEq(strategyBalAfter, strategyBalBefore);
    }
}
```

**Execution Output:**
```text
[PASS] test_RescueTokensSilentFailureOnFalseReturn()
Logs:
  Strategy balance before : 100000000000000000000
  Strategy balance after  : 100000000000000000000
  Recipient balance after : 0

Suite result: ok. 1 passed; 0 failed; 0 skipped
```

### Recommendation
Use `SafeERC20.safeTransfer`—which is already imported in `src/MYTStrategy.sol` (line 9)—so failed transfers revert atomically before emitting `TokensRescued`:

```solidity
SafeERC20.safeTransfer(IERC20(token), to, amount);
emit TokensRescued(token, to, amount);
```