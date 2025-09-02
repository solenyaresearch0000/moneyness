# Moneyness

A decentralized Automated Market Maker (AMM) for Ethereum options trading that solves crypto options market liquidity problems through advanced pricing models and DeFi principles.

## Overview

Moneyness enables permissionless options trading on Ethereum by implementing an AMM where liquidity providers deposit ETH and USDC to facilitate European-style call and put options. The protocol uses Stochastic Volatility Inspired (SVI) pricing models with Monte Carlo simulation for accurate option valuation.

**For detailed project information, roadmap, and market analysis, see: [SpurHacks - Moneyness.pdf](SpurHacks%20-%20Moneyness.pdf)**

## Key Features

- **Decentralized Options AMM**: Trade options without complex order books
- **Advanced Pricing**: SVI model with volatility smiles and dynamic spreads
- **Yield Generation**: LPs earn premiums through delta hedging strategies
- **ERC721 Option NFTs**: Each position represented as a transferable NFT
- **Permissionless Access**: Hedge/speculate on any strike price



## Technologies

- **Solidity ^0.8.19**: Smart contract development
- **Foundry**: Testing and deployment framework
- **OpenZeppelin**: ERC721 and security modules
- **Custom Libraries**: Decimal math, SVI pricing, Black-Scholes reference

## Quick Start

### Prerequisites
- [Foundry](https://book.getfoundry.sh/getting-started/installation.html)
- [Git](https://git-scm.com/downloads)

### Installation
```bash
git clone <repository-url>
cd moneyness
forge install
forge build
```

### Deployment

1. **Set Environment Variables:**
```bash
export PRIVATE_KEY=your_private_key
export RPC_URL=https://sepolia.base.org  # or your preferred network
export USDC_ADDRESS=0x036CbD53842c5426634e7929541eC2318f3dCF7e  # Base Sepolia USDC
```

2. **Deploy Contracts:**
```bash
# Deploy to Base Sepolia
forge script script/Deploy.s.sol --rpc-url $RPC_URL --broadcast --verify

# For local testing
anvil
forge script script/Deploy.s.sol --rpc-url http://localhost:8545 --broadcast
```

3. **Verify Deployment:**
```bash
forge script script/Deploy.s.sol --rpc-url $RPC_URL --verify
```

### Testing
```bash
# Run all tests
forge test

# Run with gas reporting
forge test --gas-report

# Run specific test
forge test --match-test testAddLiquidity
```

### Usage Examples

**Add Liquidity:**
```solidity
amm.addLiquidity{value: 1 ether}(2500e6); // 1 ETH + 2500 USDC
```

**Buy Option:**
```solidity
(uint256 premium,) = amm.getQuote(3000e6, 1e18, true); // $3000 strike, 1 ETH amount, call
amm.buyOption{value: premium}(3000e6, 1e18, true, premium);
```

**Exercise Option:**
```solidity
amm.exerciseOption(tokenId);
```

## Architecture

### Core Contracts
- `OptionsAMM.sol`: Main AMM contract for liquidity and options trading
- `USDC.sol`: Mock USDC for testing

### Libraries
- `DecimalMath.sol`: Fixed-point arithmetic
- `SignedDecimalMath.sol`: Signed decimal operations
- `SVIPricing.sol`: SVI model implementation
- `BlackScholes.sol`: Reference implementation

### Configuration
- **Underlying**: ETH
- **Strike Asset**: USDC
- **Pricing**: SVI model with Monte Carlo simulation
- **Options**: European calls/puts as ERC721 NFTs

## Contributing

1. Fork the repository
2. Create feature branch: `git checkout -b feature/your-feature`
3. Write tests and ensure they pass: `forge test`
4. Submit pull request with description

**Code Standards:**
- Follow Solidity style guide
- Write comprehensive tests
- Add NatSpec documentation
- Maintain >90% test coverage

## Security

⚠️ **This codebase has not been audited. Use at your own risk in production environments.**

### Known Limitations
- Hardcoded ETH price (use oracle in production)
- Fixed expiry date (should be configurable)
- Limited to ETH underlying asset

### Recommendations
- Implement price oracles (Chainlink)
- Add circuit breakers
- Multi-asset support
- Governance for parameter updates

## License

MIT License - see [LICENSE](LICENSE) file for details.

## Disclaimer

This software is for educational purposes. Not intended for production use without audits and testing. Users assume all risks.

## Acknowledgments

Presented by Vithuran K for SpurHacks 2025.
