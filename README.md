# DeFi Portfolio Management Protocol

A decentralized portfolio management protocol that separates portfolio composition decisions from trade execution through an auction-based rebalancing mechanism.

## Overview

This protocol enables:
- **Managers** to define portfolio composition (tokens and weights)
- **Market Makers** to compete via auction to execute rebalancing trades
- **Liquidity Providers** to deposit/withdraw capital and earn returns

The core innovation is the separation of "what to hold" (manager) from "how to trade" (market maker), creating a competitive marketplace for trade execution.

## Architecture

**Portfolio.sol** - Main contract implementing:
- ERC20 LP tokens representing portfolio ownership
- Auction state machine: IDLE → SUBMIT_BIDS → REVEAL_BIDS → REBALANCING
- First-price sealed-bid auction with commit-reveal pattern
- Ratio verification for rebalancing validation
- Slashing mechanism for auction violations

**MockERC20.sol** - Utility token for market maker staking

### Key Roles

- **Manager**: Proposes portfolio rebalances (tokens + weights)
- **Market Maker**: Stakes tokens, bids to execute rebalancing, receives LP tokens as payment
- **Liquidity Provider**: Deposits/withdraws capital, receives/burns LP tokens

### Auction Flow

1. Manager proposes rebalance → enters SUBMIT_BIDS phase
2. Market makers submit sealed bids (hash of bid amount + salt)
3. After duration → advances to REVEAL_BIDS phase
4. Market makers reveal bids, lowest bid wins
5. After duration → advances to REBALANCING phase
6. Winner adds tokens to rebalance portfolio, ratios verified, LP tokens minted as reward
7. Returns to IDLE state

Violations (non-reveal, timeout) result in stake slashing.

## Build and Test

This project uses [Foundry](https://book.getfoundry.sh/).

### Build
```bash
forge build
```

### Run Tests
```bash
forge test
```

The test suite includes 75 tests covering:
- Deployment validation
- LP deposit/withdraw mechanics
- Market maker staking
- Complete auction lifecycle
- Rebalancing execution and timeout
- End-to-end integration scenarios

### Test Coverage
```bash
forge coverage
```

## Key Features

- **Weight-based portfolio composition**: Weights represent token ratios, not values
- **Commit-reveal auction**: Prevents front-running of bids
- **Economic security**: Staking and slashing ensure honest participation
- **Permissionless phase advancement**: Anyone can advance auction phases after duration elapses
- **Ratio preservation invariant**: Token ratios maintained across deposits, withdrawals, and rebalancing
- **Failure recovery**: Winners can retry on ratio verification failure; timeout mechanism slashes non-performing winners