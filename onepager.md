# Moneyness - Decentralized Bitcoin Options AMM

## 1. The Problem
Decentralized crypto derivatives, especially options, face critical challenges:
- **No reliable oracles**: Existing solutions depend on expensive Chainlink feeds
- **High gas costs**: Complex Black-Scholes calculations with ln/exp operations
- **LP unprofitability**: Premiums too low to compensate for options writing risk
- **Solidity limitations**: No native floating-point math support

## 2. Our Solution: MoneynessAMM
MoneynessAMM is a **fully functional, oracle-free Bitcoin options protocol** deployed on Base. LPs deposit WETH and USDC to write covered calls and cash-secured puts. Traders buy European-style options directly from the pool with:
- **Pre-computed volatility**: Lookup table replaces expensive SVI calculations
- **Simplified Black-Scholes**: Polynomial approximations (no ln/exp)
- **18-decimal fixed-point math**: Handles Solidity's lack of floats
- **Dynamic fees**: 2-3x higher volatility + utilization-based multiplier ensures LP profitability

## 3. How It Works

**For Liquidity Providers (LPs):**
1. Deposit WETH to write **covered calls** (collateralized 1:1)
2. Deposit USDC to write **cash-secured puts** (collateralized by strike × notional)
3. Receive proportional LP shares
4. Earn **premiums** when traders buy options
5. Withdraw anytime (except locked collateral)

**For Traders:**
1. Get premium quote: `quotePremium(strike, isCall, amount)`
2. Approve USDC for premium payment
3. Buy option: `buyOption(strike, isCall, amount, maxPremium)`
4. At expiry, settle: `settleOption(optionId, settlementPrice)`
5. Receive **intrinsic value** if ITM, LPs keep premium if OTM

**Key Mechanics:**
- **Moneyness-based volatility**: OTM options have higher vol (volatility smile)
- **Dynamic fee multiplier**: 1.0x at <40% utilization → 2.0x at >80% utilization
- **Utilization caps**: Maximum 98% to protect LP solvency
- **No oracle needed** (PoC): Hardcoded $120k BTC price

## 4. Why MoneynessAMM?

**For Liquidity Providers:**
- **Profitable premiums**: 50% base volatility (2-3x higher than realized)
- **Dynamic fees**: Higher premiums when pool is highly utilized
- **Permissionless**: No KYC, anyone can become an LP
- **Protected collateral**: Can't withdraw locked positions

**For Traders:**
- **Any strike**: Fully customizable call/put options
- **Transparent pricing**: All calculations on-chain, no black boxes
- **Slippage protection**: Max premium parameter prevents front-running
- **European settlement**: Exercise at expiry only (gas efficient)

**For the Market:**
- **True on-chain price discovery**: No off-chain orderbooks
- **Gas optimized**: ~70% cheaper than full Black-Scholes
- **No oracle risk**: No dependency on external price feeds (PoC)
- **Composable**: ERC20 collateral, standard DeFi primitives

## 5. Target Audience

- **Yield Seekers**: LPs earning 15-30% APY from option premiums
- **Retail Traders**: Simple interface for buying BTC call/put options
- **DeFi Protocols**: Treasury hedging, structured products integration
- **Speculators**: Leverage BTC volatility without liquidation risk

## 6. Project Vision

To become the **leading on-chain Bitcoin options protocol** by solving the crypto derivatives trilemma:
1. ✅ **Decentralized**: No oracles, no off-chain components
2. ✅ **Gas Efficient**: Simplified math, pre-computed tables
3. ✅ **Profitable for LPs**: Higher volatility + dynamic fees

**Roadmap:**
- **Phase 1 (Current)**: PoC on Base Sepolia with hardcoded BTC price
- **Phase 2**: Integrate Chainlink BTC/USD oracle for mainnet
- **Phase 3**: Multi-asset support (ETH, SOL, ARB options)
- **Phase 4**: Automated market making with delta-hedging strategies

**Market Opportunity:**
As Bitcoin ETFs drive institutional adoption and on-chain derivatives volume exceeds $100B, Moneyness positions itself as the permissionless, capital-efficient alternative to centralized options exchanges.
