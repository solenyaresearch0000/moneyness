# Moneyness

A fully functional decentralized Automated Market Maker (AMM) for Bitcoin options trading on Base, solving crypto options market liquidity problems through gas-optimized pricing and oracle-free design.

## Overview

Moneyness enables permissionless Bitcoin options trading where liquidity providers (LPs) deposit WETH and USDC to write covered calls and cash-secured puts. Traders buy European-style options directly from the pool. The protocol uses pre-computed volatility lookup tables and simplified Black-Scholes pricing for gas efficiency.

**Key Innovation**: No oracles required. All pricing logic runs entirely on-chain using fixed-point arithmetic and pre-computed volatility surfaces.

**For detailed project information, see: [Moneyness - PD.pdf](Moneyness%20-%20PD.pdf)**

## Key Features

- **Fully On-Chain**: No oracle dependencies - uses hardcoded BTC price ($120k) for PoC
- **Gas-Optimized Pricing**: Simplified Black-Scholes with polynomial approximations (no ln/exp)
- **Pre-Computed Volatility**: Lookup table replaces expensive on-chain SVI calculations
- **LP Profitability**: 2-3x higher volatility + dynamic fee multiplier based on utilization
- **Fixed-Point Math**: 18-decimal precision throughout (accounts for Solidity limitations)
- **Covered Calls**: LPs deposit WETH, traders buy call options
- **Cash-Secured Puts**: LPs deposit USDC, traders buy put options
- **Utilization Caps**: Maximum 98% utilization to protect LP solvency



## Technologies

- **Solidity ^0.8.19**: Smart contract development
- **Foundry**: Testing and deployment framework
- **OpenZeppelin**: SafeERC20, ReentrancyGuard, Ownable
- **Custom Libraries**:
  - `DecimalMath.sol`: Fixed-point arithmetic (18 decimals)
  - `SignedDecimalMath.sol`: Signed decimal operations
  - `SimplifiedBS.sol`: Gas-optimized Black-Scholes
  - `VolatilityOracle.sol`: Pre-computed volatility lookup + dynamic fees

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
export BASE_SEPOLIA_RPC=https://sepolia.base.org
```

2. **Deploy Contracts:**
```bash
# Deploy to Base Sepolia (deploys MockERC20 WETH/USDC + MoneynessAMM)
forge script script/Deploy.s.sol --rpc-url $BASE_SEPOLIA_RPC --broadcast --verify

# For local testing
anvil
forge script script/Deploy.s.sol --rpc-url http://localhost:8545 --broadcast
```

3. **Interact with Deployed Contracts:**
```bash
# The script outputs WETH, USDC, and AMM addresses
# Example: Mint test tokens, approve AMM, deposit liquidity
```

### Testing
```bash
# Run all tests
forge test

# Run with gas reporting
forge test --gas-report

# Run specific test
forge test --match-test test_LPDeposit
forge test --match-test test_BuyCallOption
```

### Usage Examples

**LP Deposits Liquidity:**
```solidity
// Approve WETH and USDC first
weth.approve(address(amm), 10e18);
usdc.approve(address(amm), 100_000e6);

// Deposit 10 WETH + $100k USDC
amm.depositLiquidity(10e18, 100_000e6);
```

**Trader Buys Call Option:**
```solidity
// Get premium quote for ATM call: $120k strike, 1 BTC notional
uint256 premium = amm.quotePremium(120_000e18, true, 1e18);

// Approve USDC for premium
usdc.approve(address(amm), premium);

// Buy option
uint256 optionId = amm.buyOption(
    120_000e18,  // strike
    true,        // isCall
    1e18,        // amount (1 BTC)
    premium      // maxPremium (slippage protection)
);
```

**Settle Option at Expiry:**
```solidity
// At expiry, anyone can settle with final BTC price
amm.settleOption(optionId, 130_000e18); // Settle at $130k (ITM)
// Trader receives intrinsic value, LP keeps premium if OTM
```

**LP Withdraws:**
```solidity
uint256 shares = amm.lpShares(msg.sender);
amm.withdrawLiquidity(shares); // Withdraw proportional WETH/USDC
```

## Architecture

### Core Contracts
- **`MoneynessAMM.sol`**: Main AMM contract for Bitcoin options
  - LP deposit/withdraw with proportional shares
  - Option buying with dynamic premium calculation
  - Settlement at expiry with intrinsic value payouts
  - Utilization tracking and caps

### Libraries
- **`DecimalMath.sol`**: Fixed-point arithmetic (18 decimals)
- **`SignedDecimalMath.sol`**: Signed decimal operations for d1/d2 calculations
- **`SimplifiedBS.sol`**: Gas-optimized Black-Scholes
  - Polynomial approximations for normal CDF
  - No ln/exp operations (gas efficient)
- **`VolatilityOracle.sol`**: Pre-computed volatility + dynamic fees
  - Moneyness-based volatility lookup (volatility smile)
  - Dynamic fee multiplier based on utilization

### Configuration
- **Underlying**: Bitcoin (BTC) priced in USD
- **Collateral**: WETH (calls) and USDC (puts)
- **Spot Price**: Hardcoded $120,000 (replace with oracle in production)
- **Pricing**: Simplified Black-Scholes with pre-computed volatility
- **Options**: European calls/puts, settled at expiry
- **Expiry**: Configurable (default 30 days)
- **Max Utilization**: 98%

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

⚠️ **This codebase is a Proof of Concept and has NOT been audited. Use at your own risk in production environments.**

### Known Limitations
- Hardcoded BTC price ($120k) - **MUST use Chainlink oracle in production**
- Pre-computed volatility table - not adaptive to market conditions
- Single expiry per deployment - should support multiple expiries
- Limited to BTC/WETH/USDC - multi-asset support needed
- Settlement requires manual price input - should use oracle

### Production Recommendations
- **Integrate Chainlink BTC/USD oracle** for real-time pricing
- **Adaptive volatility** based on recent market data
- **Multiple expiry dates** for different option tenors
- **Circuit breakers** for extreme market conditions
- **Governance** for volatility parameters and fee adjustments
- **Full audit** before mainnet deployment

## License

MIT License - see [LICENSE](LICENSE) file for details.

## Disclaimer

This software is for educational purposes. Not intended for production use without audits and testing. Users assume all risks.

