# Security Audit Report: Alchemix v3 (`PerpetualGauge.sol`)

## Executive Summary

- **Target Contract:** `src/PerpetualGauge.sol`
- **Vulnerable State / Functions:** `strategyList` (Line 175), `registerNewStrategy(uint256, uint256)` (Lines 110–113), `getCurrentAllocations(uint256)` (Lines 115–136)
- **Methodology:** Slither Static Analysis, Manual Code Review
- **Findings Summary:** 1 Low / QA (`[L-02]`)

---

## [L-02] Uninitialized State Mapping `strategyList` in `PerpetualGauge.sol` Breaks Allocation Tracking and Execution

### Severity
**Low / QA**

### Summary
The state mapping `mapping(uint256 => uint256[]) public strategyList` in `src/PerpetualGauge.sol` is never populated anywhere in the contract. Specifically, `registerNewStrategy(uint256 ytId, uint256 strategyId)` updates `lastStrategyAddedAt[ytId]` but leaves an unimplemented `// TODO` instead of pushing `strategyId` into `strategyList[ytId]`. Because `strategyList[ytId].length` remains permanently `0`, `getCurrentAllocations(uint256)` always returns empty arrays and `executeAllocation(uint256, uint256)` consistently reverts with `"No allocations"`.

### Vulnerability Details
In `src/PerpetualGauge.sol`, `strategyList` is declared at Line 175 and read inside `getCurrentAllocations` (Lines 115–136), while `registerNewStrategy` (Lines 110–113) omits pushing the strategy ID into the array:

```solidity
// Lines 110-113: Missing strategyList[ytId].push(strategyId)
function registerNewStrategy(uint256 ytId, uint256 strategyId) external nonReentrant {
    lastStrategyAddedAt[ytId] = block.timestamp;
    // TODO
}

// Lines 115-129: Iterates over strategyList[ytId].length (permanently 0)
function getCurrentAllocations(uint256 ytId) public view
    returns (uint256[] memory strategyIds, uint256[] memory normalizedWeights)
{
    uint256 n = strategyList[ytId].length;
    strategyIds = new uint256[](n);
    normalizedWeights = new uint256[](n);
    // ...
}

// Lines 138-140: Downstream execution reverts because sIds.length == 0
function executeAllocation(uint256 ytId, uint256 totalIdleAssets) external nonReentrant {
    (uint256[] memory sIds, uint256[] memory weights) = getCurrentAllocations(ytId);
    require(sIds.length > 0, "No allocations");
    // ...
}

// Line 175
mapping(uint256 => uint256[]) public strategyList;
```

### Impact
- **Broken Allocation Tracking:** `getCurrentAllocations(ytId)` always returns empty `strategyIds` and `normalizedWeights` arrays even after strategies are registered.
- **Denial of Service on Allocation Execution:** Calling `executeAllocation(ytId, totalIdleAssets)` permanently reverts on `require(sIds.length > 0, "No allocations")`, blocking idle asset allocation for any `ytId`.

### Proof of Concept (Foundry)
- **Test File:** [`poc/PerpetualGaugeUninitializedState.t.sol`](./poc/PerpetualGaugeUninitializedState.t.sol)
- **Verified Tests:**
  - `test_StrategyListRemainsEmptyAfterRegistration()`: Calls `registerNewStrategy(1, 101)` and verifies `strategyList(1, 0)` still reverts out-of-bounds because `strategyList[1]` remains empty.
  - `test_GetCurrentAllocationsReturnsEmptyAndBlocksExecution()`: Verifies `getCurrentAllocations(1)` returns zero-length arrays and `executeAllocation(1, 100 ether)` reverts with `"No allocations"`.

```bash
forge test --match-path test/PerpetualGaugeUninitializedState.t.sol -vvv
```

### Recommendation
Complete the `registerNewStrategy` implementation with proper access control and duplicate checks so registered strategy IDs are appended to `strategyList[ytId]`:

```solidity
mapping(uint256 => mapping(uint256 => bool)) public isStrategyRegistered;

function registerNewStrategy(uint256 ytId, uint256 strategyId) external onlyOwner nonReentrant {
    require(!isStrategyRegistered[ytId][strategyId], "Strategy already registered");
    isStrategyRegistered[ytId][strategyId] = true;
    strategyList[ytId].push(strategyId);
    lastStrategyAddedAt[ytId] = block.timestamp;
}
```