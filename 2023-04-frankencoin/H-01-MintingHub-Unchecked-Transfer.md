# Security Audit Report: Frankencoin (`2023-04-frankencoin`)

- **Target:** `contracts/MintingHub.sol` (`openPosition`)
- **Methodology:** Static Analysis (Slither), Manual Code Review, Foundry PoC

---

## [H-01] Unchecked Return Value on ERC20 Transfers in `MintingHub.sol`

### Severity
**High**

### Description
The `openPosition` function executes token transfers using the standard ERC20 `transferFrom` function without validating the boolean return value. Certain non-standard ERC20 implementations (such as ZRX) do not revert automatically when a transfer fails (e.g., due to insufficient balance or allowance), and instead return `false`.

### Impact
Because `MintingHub.openPosition` does not check for a `false` return value, execution continues as if the transfer succeeded. A malicious actor can call `openPosition` using an ERC20 token that returns `false` on failure with zero balance or allowance to bypass the `OPENING_FEE` payment or open a position with zero initial collateral. The contract still registers the minted position in `zchf`, allowing unbacked or undercollateralized positions to be created and potentially draining protocol reserves.

### Vulnerable Code
Location: `contracts/MintingHub.sol` (Lines 105-113)

```solidity
function openPosition(
    address _collateralAddress, uint256 _minCollateral, uint256 _initialCollateral,
    uint256 _mintingMaximum, uint256 _initPeriodSeconds, uint256 _expirationSeconds, uint256 _challengeSeconds,
    uint32 _mintingFeePPM, uint256 _liqPrice, uint32 _reservePPM) public returns (address) {
    IPosition pos = IPosition(
        POSITION_FACTORY.createNewPosition(
            msg.sender,
            // ...
        )
    );
    zchf.registerPosition(address(pos));

    // [VULNERABLE CODE] Executing transfer without checking the return value
    zchf.transferFrom(msg.sender, address(zchf.reserve()), OPENING_FEE);

    require(_initialCollateral >= _minCollateral, "must start with min col");

    // [VULNERABLE CODE] Executing transfer without checking the return value
    IERC20(_collateralAddress).transferFrom(msg.sender, address(pos), _initialCollateral);

    return address(pos);
}
```

### Proof of Concept (Foundry)
- **Test File:** [`poc/MintingHubUncheckedTransferTest.t.sol`](./poc/MintingHubUncheckedTransferTest.t.sol)

A Foundry test using `MockFalseERC20` (returning `false` on insufficient balance/allowance) demonstrates that an attacker with `0` balance and `0` allowance can successfully register a new position with `0` collateral deposited:

```bash
forge test --match-path test/MintingHubUncheckedTransferTest.t.sol -vvv
```

**Execution Output:**
```text
Ran 1 test for test/MintingHubUncheckedTransferTest.t.sol:MintingHubUncheckedTransferTest
[PASS] test_UncheckedReturnValueAllowsZeroCollateralPosition() (gas: 157228)
Logs:
  Registered Position Address: 0x0000000000000000000000000000000000001337
  Collateral inside Position : 0

Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 4.42ms (1.25ms CPU time)
```

### Mitigation
Use OpenZeppelin's `SafeERC20` library (`safeTransferFrom`) to validate return values and revert consistently across all ERC20 token implementations:

```solidity
using SafeERC20 for IERC20;
using SafeERC20 for IFrankencoin;

zchf.safeTransferFrom(msg.sender, address(zchf.reserve()), OPENING_FEE);

require(_initialCollateral >= _minCollateral, "must start with min col");

IERC20(_collateralAddress).safeTransferFrom(msg.sender, address(pos), _initialCollateral);
```
