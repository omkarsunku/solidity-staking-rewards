# 💸 StakingRewards — Linear Reward Streaming (Synthetix pattern)

Stake one ERC-20 token, earn another as rewards that stream **linearly over time**. Implements the battle-tested **Synthetix `rewardPerToken` accumulator** — the most widely used staking-rewards design in DeFi.

## Why this pattern matters

A naive staking contract loops over every user to distribute rewards — which runs out of gas as users grow. This design keeps a **single global accumulator** that advances with time, and settles each user's share **lazily** when they interact. Reward math is **O(1) per user**, regardless of how many stakers exist. This is the exact mechanism behind Synthetix, Uniswap's liquidity mining, and countless others.

## Core accounting

```
rewardPerToken() = stored + (elapsed * rewardRate * 1e18) / totalStaked
earned(user)     = balance[user] * (rewardPerToken() - paid[user]) / 1e18 + rewards[user]
```

The `updateReward` modifier settles both values before any balance change — the key to correctness.

## Security practices demonstrated

| Practice | Where |
| --- | --- |
| **SafeERC20** transfers | `stake` / `withdraw` / `getReward` |
| **ReentrancyGuard** on all state-changing entry points | all externals |
| **Checks-Effects-Interactions** | `getReward` zeroes `rewards` before transfer |
| **Custom errors** | `ZeroAmount`, `InsufficientStake` |
| **Settle-before-mutate** accounting | `updateReward` modifier |

## Contracts

- **`StakingRewards.sol`** — the staking + reward-streaming logic.
- **`MockERC20.sol`** — freely-mintable token used only by the test suite.

## Run the tests (Hardhat)

```bash
npm init -y
npm install --save-dev hardhat @nomicfoundation/hardhat-toolbox @openzeppelin/contracts
npx hardhat init        # choose "JavaScript project"
npx hardhat test
```

[`test/StakingRewards.js`](test/StakingRewards.js) covers accrual over time, claiming, withdrawal, and revert paths.

## License

MIT © Omkar Sai Sunku
