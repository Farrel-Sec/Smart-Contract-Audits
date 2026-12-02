# Smart Contract Security Audits Portfolio

Independent smart contract security reviews, vulnerability analyses, and reproducible Foundry Proof-of-Concept (PoC) exploits.

## Validated Audit Findings

| Protocol | Target Contract | Finding ID | Severity | Vulnerability | Report & PoC |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Exactly Protocol** | `EigenServiceManager.sol` | `[H-01]` | High | Reentrancy and Stale Balance Read in `slash()` | [Folder](./exactly-protocol/) |
| **Frankencoin** | `MintingHub.sol` | `[H-01]` | High | Unchecked ERC20 Return Value in `openPosition()` | [Folder](./2023-04-frankencoin/) |
| **SatLayer** | `SatlayerPool.sol` | `[H-01]` | High | Reentrancy in `migrate()` Bypasses CEI Pattern | [Folder](./satlayer/) |
| **Alchemix v3** | `MYTStrategy.sol` | `[L-01]` | Low | Unchecked ERC20 `transfer` Return Value in `rescueTokens()` | [Folder](./alchemix-v3/) |
| **Alchemix v3** | `PerpetualGauge.sol` | `[L-02]` | Low / QA | Uninitialized `strategyList` Mapping Breaks Allocation Execution | [Folder](./alchemix-v3/) |

## Static Analysis Triage & False Positive Studies

* **[Slither False Positive Triage](./slither-false-positive-triage/):** Manual code reviews dismissing false-positive automated detector alerts (`AntePool`, `BeefyUniV2Zap`, `FullMath`, `TempoBridgeUpgradeable`).

## Repository Structure

```text
Smart-Contract-Audits/
├── 2023-04-frankencoin/            # Verified report & Foundry PoC
├── alchemix-v3/                    # Verified reports & Foundry PoCs
├── exactly-protocol/               # Verified report & Foundry PoC
├── satlayer/                       # Verified report & Foundry PoC
├── slither-false-positive-triage/  # Static analysis false-positive dismissals
└── README.md
