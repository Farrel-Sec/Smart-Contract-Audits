# [H-01] Potential Reentrancy and Stale Balance Read in `EigenServiceManager.slash()`

## Executive Summary

- **Finding ID:** H-01
- **Severity:** High
- **Impact:** High
- **Confidence:** Medium
- **Target Contract:** `contracts/delegation/providers/eigenlayer/EigenServiceManager.sol`
- **Vulnerable Function:** `slash(address, address, uint256, uint48)` (Lines 58–86)
- **Category:** Reentrancy / State Integrity / Violation of Checks-Effects-Interactions (CEI) Pattern

---

## Vulnerability Details

A high-severity **Reentrancy and Stale State Read** vulnerability was identified in the `slash()` function of `EigenServiceManager.sol`. The function measures collateral balances prior to initiating an external call, executes inter-contract calls to slash operators/strategies, and subsequently evaluates the balance change post-call.

### Code Analysis

```solidity
// File: contracts/delegation/providers/eigenlayer/EigenServiceManager.sol (Lines 58-86)

function slash(
    address _strategy,
    address _operator,
    uint256 _slashShare,
    uint48 _slashWad
) external {
    // 1. CHECK / INITIAL READ: Pre-slash balance is cached
    uint256 beforeSlash = _slashedCollateral.balanceOf(address(this)); // Line 72

    // 2. INTERACTION: External call to external contracts
    _slash(_strategy, _operator, _slashShare); // Line 78
    // -> Internally calls: IAllocationManager($.eigen.allocationManager).slashOperator(...)
    // -> Internally calls: IStrategyManager($.eigen.strategyManager).clearBurnOrRedistributableSharesByStrategy(...)

    // 3. POST-INTERACTION EVALUATION: Balance read after external call
    uint256 afterSlash = _slashedCollateral.balanceOf(address(this));
    uint256 slashedAmount = beforeSlash - afterSlash;

    // 4. CONDITION CHECK WITH POTENTIALLY STALE DATA
    if (slashedAmount == 0) { // Line 82
        revert SlashFailed();
    }
}
```

### Vulnerability Mechanism

1. **Unprotected External Call:** Line 78 initiates external calls to `allocationManager` and `strategyManager`. If any external strategy implementation or token hook triggers execution flow control back to an untrusted contract, a reentrancy attack vector is opened.
2. **State Desynchronization:** During reentrancy, an attacker can manipulate `_slashedCollateral` balances before line 82 is reached.
3. **Stale Data Evaluation:** Because `beforeSlash` was captured prior to the external call, any state modification during the external interaction invalidates `slashedAmount = beforeSlash - afterSlash`, leading to incorrect validation or Denial-of-Service (DoS).

---

## Impact

- **Logic Bypass & DoS:** An attacker can manipulate internal collateral balances during slash execution, causing legitimate slashing operations to unexpectedly revert (`SlashFailed`).
- **State Inconsistency:** Reentering `slash()` or dependent state functions within the execution context violates accounting invariants.

---

## Proof of Concept (Foundry)

- **Test File:** [`poc/EigenServiceManagerReentrancy.t.sol`](./poc/EigenServiceManagerReentrancy.t.sol)

```bash
forge test --match-path test/EigenServiceManagerReentrancy.t.sol -vvv
```

---

## Remediation & Mitigation

Inherit OpenZeppelin's `ReentrancyGuardUpgradeable` (or `ReentrancyGuard`) and apply the `nonReentrant` modifier to `slash()` as well as any state-sharing functions:

```diff
+ import { ReentrancyGuardUpgradeable } from "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";

- contract EigenServiceManager is ... {
+ contract EigenServiceManager is ..., ReentrancyGuardUpgradeable {

      function slash(
          address _strategy,
          address _operator,
          uint256 _slashShare,
          uint48 _wiggle
-     ) external onlyOwner {
+     ) external onlyOwner nonReentrant {
          uint256 beforeSlash = _slashedCollateral.balanceOf(address(this));
          _slash(_strategy, _operator, _slashShare);
      }
  }
```
