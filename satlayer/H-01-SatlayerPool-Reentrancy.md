# Security Audit Report: SatLayer (`SatlayerPool.sol`)

## Executive Summary

- **Target Contract:** `src/SatlayerPool.sol`
- **Vulnerable Function:** `migrate(address[], string)`
- **Findings Summary:** 1 High (`[H-01]`), 1 Low (`[L-01]`), 1 Informational/QA (`[QA-01]`)

---

## [H-01] Reentrancy Vulnerability in `migrate` Function Allows Attackers to Drain Pool Funds

### Severity
**High**

### Summary
The `migrate` function in `SatlayerPool.sol` is vulnerable to a reentrancy attack due to the absence of a reentrancy guard and a critical violation of the Checks-Effects-Interactions (CEI) pattern. The function performs external calls to token contracts before updating the protocol's internal state, allowing a malicious actor to re-enter the function, bypass balance checks, and execute duplicate migrations within a single transaction.

### Vulnerability Details
Within `SatlayerPool.sol`, the `external` function `migrate` allows users to migrate their staked assets. However, the execution order violates the Checks-Effects-Interactions (CEI) pattern:

1. **Checks:** The function reads the user's staked balance via `getUserTokenBalance`:
   ```solidity
   _amounts[i] = getUserTokenBalance(_tokens[i], msg.sender);
   if (_amounts[i] == 0) revert UserDoesNotHaveStake();
   ```
2. **Interactions:** Immediately after checking the balance—and *before* burning the user's receipt tokens to deduct internal accounting—the contract executes an external `approve` call on the underlying token contract:
   ```solidity
   IERC20Metadata(_tokens[i]).approve(migrator, _amounts[i]);
   ReceiptToken(tokenMap[_tokens[i]]).burn(msg.sender, _amounts[i]);
   ```
3. **Missing Effects & Locks:** Internal state is not updated prior to the external call, nor is `migrate` protected by a `nonReentrant` modifier.

If a whitelisted staking token implements callback mechanisms (such as ERC-777/ERC-677 hooks), execution flow is handed over during `IERC20Metadata(_tokens[i]).approve(...)` while `ReceiptToken(tokenMap[_tokens[i]]).balanceOf(msg.sender)` still holds the full unburned balance. An attacker can re-enter `migrate()` recursively, pass `getUserTokenBalance` a second time, and trigger `IMigrator(migrator).migrate(...)` multiple times in a single transaction.

### Impact
**High.** Direct and permanent loss of pool funds. An attacker can exploit the reentrancy vector to repeatedly trigger the migration process and double-credit migrated balances.

### Proof of Concept (Foundry)
- **Test File:** [`poc/SatlayerPoolReentrancy.t.sol`](./poc/SatlayerPoolReentrancy.t.sol)
- **Verified Tests:**
  - `test_ReentrancyInMigrateBypassesCEI()`: Demonstrates re-entering `migrate()` during the `approve()` callback while receipt tokens remain unburned, executing `IMigrator.migrate()` twice (`200 ether` total credited from a `100 ether` stake).
  - `test_UncheckedApproveBurnsReceiptSilentlyOnFailure()`: Demonstrates `[L-01]` where `approve()` returns `false`, leaving migrator allowance at `0` while `ReceiptToken.burn()` permanently burns the user's receipt tokens.

```bash
forge test --match-path test/SatlayerPoolReentrancy.t.sol -vvv
```

### Recommendation
1. **Apply a Reentrancy Guard (`nonReentrant`):** Inherit OpenZeppelin's `ReentrancyGuard` and apply the `nonReentrant` modifier to `migrate`.
2. **Enforce the CEI Pattern:** Burn the user's `ReceiptToken` balance *before* executing external token approvals and migrator calls.
3. **Use `SafeERC20`:** Replace raw `approve()` with `forceApprove()` so non-standard tokens returning `false` revert safely.

```solidity
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract SatlayerPool is ISatlayerPool, Ownable, Pausable, ReentrancyGuard {
    function migrate(
        address[] calldata _tokens,
        string calldata destinationAddress
    ) external whenNotPaused nonReentrant {
        if (migrator == address(0)) revert MigratorNotSet();
        uint256 length = _tokens.length;
        if (length == 0) revert TokenArrayCannotBeEmpty();

        uint256[] memory _amounts = new uint256[](length);

        for (uint256 i; i < length; ) {
            // CHECKS
            _amounts[i] = getUserTokenBalance(_tokens[i], msg.sender);
            if (_amounts[i] == 0) revert UserDoesNotHaveStake();

            // EFFECTS
            ReceiptToken(tokenMap[_tokens[i]]).burn(msg.sender, _amounts[i]);

            // INTERACTIONS
            IERC20Metadata(_tokens[i]).forceApprove(migrator, _amounts[i]);

            unchecked {
                ++i;
            }
        }

        emit Migrate(++eventId, msg.sender, destinationAddress, migrator, _tokens, _amounts);
        IMigrator(migrator).migrate(msg.sender, destinationAddress, _tokens, _amounts);
    }
}
```

---

## Low & QA Findings

### [L-01] Unused Return Value of ERC20 `approve`
- **Severity:** Low
- **Description:** Line 101 in `SatlayerPool.sol` calls `IERC20Metadata(_tokens[i]).approve(migrator, _amounts[i])` without verifying its boolean return value. Non-standard ERC20 tokens return `false` on failure instead of reverting. Consequently, execution proceeds to `ReceiptToken.burn()`, destroying the user's receipt tokens even though the migrator never received token allowance.
- **Code Snippet:**
  ```solidity
  // Line 101
  IERC20Metadata(_tokens[i]).approve(migrator, _amounts[i]);
  ```
- **Recommendation:** Use OpenZeppelin's `SafeERC20` library (`forceApprove`) so failed approvals revert the transaction.

---

### [QA-01] Dangerous Strict Equality
- **Severity:** Informational / QA
- **Description:** Line 99 checks `if (_amounts[i] == 0) revert UserDoesNotHaveStake();`. While strict equality on balances can be risky in certain accounting designs, checking for zero stake here is intentional to prevent empty migrations.
- **Code Snippet:**
  ```solidity
  // Line 99
  if (_amounts[i] == 0) revert UserDoesNotHaveStake();
  ```
- **Recommendation:** Acknowledge as intended design, or enforce a minimum migration threshold (`_amounts[i] < MIN_MIGRATION_AMOUNT`) to prevent dust migration spam.