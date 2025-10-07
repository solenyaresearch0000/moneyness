# Moneyness Smart Contract Logic

## Goal
Create a permissionless, oracle-free Bitcoin options market where traders can buy call/put options from liquidity providers (LPs) who deposit WETH (for covered calls) or USDC (for cash-secured puts). The protocol uses **pre-computed volatility** and **simplified Black-Scholes** pricing to enable fully on-chain options trading without external dependencies.

## Key Features
1. **No Oracles**: Hardcoded $120,000 BTC spot price (PoC) - eliminates oracle risk
2. **Fixed-Point Math**: All calculations use 18-decimal precision to handle Solidity's lack of floats
3. **Gas-Optimized Pricing**: Simplified Black-Scholes with polynomial approximations (no ln/exp)
4. **Dynamic Fees**: Premiums increase with pool utilization to ensure LP profitability
5. **European Settlement**: Options exercised at expiry only - gas efficient

## Smart Contract Architecture

### Core Contract: `MoneynessAMM.sol`

**State Variables:**
- `pool`: Total/locked WETH and USDC, LP shares
- `lpShares[address]`: LP's proportional shares for withdrawals
- `options[id]`: Option position data (buyer, strike, amount, isCall, premium, settled)
- `EXPIRY`: Immutable expiry timestamp (e.g., 30 days from deployment)
- `MAX_UTILIZATION`: 98% cap to protect LP solvency

**Key Functions:**

#### 1. LP Deposits Liquidity
```solidity
function depositLiquidity(uint256 wethAmount, uint256 usdcAmount) external
```
- LPs deposit WETH to write covered calls
- LPs deposit USDC to write cash-secured puts
- Receives proportional shares based on total value
- **First deposit**: shares = wethAmount + (usdcAmount / $120k)
- **Subsequent deposits**: shares proportional to existing pool

#### 2. Trader Buys Option
```solidity
function buyOption(
    uint256 strike,    // Strike price (18 decimals, e.g., 120_000e18 = $120k)
    bool isCall,       // true = call, false = put
    uint256 amount,    // BTC notional (18 decimals, e.g., 1e18 = 1 BTC)
    uint256 maxPremium // Slippage protection (6 decimals USDC)
) external returns (uint256 optionId)
```

**Pricing Logic:**
1. Get spot price: `VolatilityOracle.getBTCSpotPrice()` → $120,000 (hardcoded)
2. Calculate moneyness: `strike / spot` (e.g., $125k/$120k = 1.042 for 5% OTM call)
3. Get implied volatility from lookup table:
   - ATM (0.95-1.05): 50% base vol
   - OTM puts (<0.90): 62.5% vol (+25%)
   - OTM calls (>1.15): 62.5% vol (+25%)
4. Calculate premium using `SimplifiedBS.calculatePremium()`:
   - d1 ≈ (S-K) / (σ√T) for moneyness near 1
   - N(d1), N(d2) using polynomial approximation
   - Call: C = S·N(d1) - K·N(d2)
   - Put: P = K·N(-d2) - S·N(-d1)
5. Apply dynamic fee multiplier based on utilization:
   - 0-40%: 1.0x
   - 40-60%: 1.2x
   - 60-80%: 1.5x
   - 80-100%: 2.0x
6. Lock collateral:
   - **Calls**: Lock `amount` WETH (1 WETH per 1 BTC notional)
   - **Puts**: Lock `strike × amount` USDC (e.g., $120k × 1 BTC = 120,000 USDC)
7. Collect premium in USDC, mint option NFT

#### 3. Settlement at Expiry
```solidity
function settleOption(uint256 optionId, uint256 settlementPrice) external
```
- Anyone can call after EXPIRY timestamp
- Calculate intrinsic value:
  - **Call**: max(settlement - strike, 0)
  - **Put**: max(strike - settlement, 0)
- **If ITM**: Transfer payout to trader, LP takes loss
- **If OTM**: Unlock collateral, LP keeps premium and collateral

#### 4. LP Withdraws
```solidity
function withdrawLiquidity(uint256 sharesToBurn) external
```
- Withdraw proportional WETH/USDC based on shares
- **Cannot withdraw locked collateral** (reverts if attempt)
- Burns shares, transfers assets

## Pricing Libraries

### `VolatilityOracle.sol`
**Pre-computed volatility lookup table** (no expensive SVI calculations):

```solidity
function getImpliedVolatility(uint256 moneyness, uint256 timeToExpiry)
    returns (uint256 impliedVol)
```

| Moneyness (K/S) | Volatility | Example |
|---|---|---|
| <0.85 | 70% | $100k put (deep OTM) |
| 0.85-0.90 | 62.5% | $110k put (OTM) |
| 0.90-0.95 | 57.5% | $115k put (slight OTM) |
| 0.95-1.05 | 50% | $120k (ATM) |
| 1.05-1.10 | 55% | $125k call (slight OTM) |
| 1.10-1.15 | 57.5% | $130k call (OTM) |
| >1.15 | 62.5% | $140k call (deep OTM) |

**Time adjustment**: Shorter expiries get higher vol (vol ∝ √(30 days / timeToExpiry))

**Dynamic fee multiplier**:
```solidity
function getDynamicFeeMultiplier(uint256 utilization) returns (uint256)
```
- Ensures LP profitability when pool is highly utilized
- Prevents over-utilization and insolvency risk

### `SimplifiedBS.sol`
**Gas-optimized Black-Scholes** without ln/exp:

```solidity
function calculatePremium(
    uint256 spot,
    uint256 strike,
    uint256 timeToExpiry,
    uint256 volatility,
    bool isCall
) returns (uint256 premium)
```

**Key optimizations:**
1. **d1/d2 approximation**: For S≈K, d1 ≈ (S-K)/(σ√T) instead of ln(S/K)/(σ√T)
2. **Normal CDF**: Abramowitz & Stegun polynomial (accurate to 0.0001)
3. **exp(-x²/2) approximation**: 1/(1 + x²/2) for small x
4. **Minimum premium**: 1% of spot to prevent dust

**Normal CDF formula**:
```
N(x) ≈ 1 - pdf(x) × polynomial(x)
where pdf(x) = exp(-x²/2) / √(2π)
```

### `DecimalMath.sol`
**Fixed-point arithmetic** (18 decimals):

```solidity
uint256 constant UNIT = 1e18; // 1.0

function multiplyDecimal(uint256 x, uint256 y) returns (uint256) {
    return (x * y) / UNIT;
}

function divideDecimal(uint256 x, uint256 y) returns (uint256) {
    return (x * UNIT) / y;
}
```

**Example**: To calculate 0.5 × 1.2:
```
(500000000000000000 × 1200000000000000000) / 1e18 = 600000000000000000 (0.6)
```

## Hypothetical Call Example

**Scenario:**
- Current BTC price: $120,000
- Pool expiry: 30 days
- Utilization: 30% (low)

**LP (Alice) Deposits:**
- Deposits 10 WETH to write covered calls
- Receives 10e18 LP shares

**Trader (Bob) Buys Call:**
- Strike: $125,000 (4.17% OTM)
- Notional: 1 BTC (1e18)
- Moneyness: 1.042 → 55% implied vol (from lookup table)
- Premium calculation:
  - Simplified BS: ~0.08 WETH (8% of notional)
  - Dynamic fee: 1.0x (low utilization)
  - **Total premium: 0.08 WETH = 9,600 USDC**
- Collateral locked: 1 WETH

**Settlement at Expiry:**

**Case 1: BTC at $130,000 (ITM by $5,000)**
- Intrinsic value: $130k - $125k = $5k
- Bob receives: $5k / $130k BTC = 0.0385 WETH
- Alice loses: 0.0385 WETH from collateral
- Alice keeps: 9,600 USDC premium
- **Bob profit**: 0.0385 - 0.08 = -0.0415 WETH loss (paid too much premium)
- **Alice profit**: 9,600 USDC - ($5k value) = $4,600 profit

**Case 2: BTC at $122,000 (OTM)**
- Intrinsic value: 0
- Bob receives: nothing
- Alice keeps: 1 WETH collateral + 9,600 USDC premium
- **Bob profit**: -9,600 USDC (premium paid)
- **Alice profit**: 9,600 USDC (100% of premium)

## Hypothetical Put Example

**Scenario:**
- Current BTC price: $120,000
- Pool expiry: 30 days

**LP (Alice) Deposits:**
- Deposits 120,000 USDC to write cash-secured puts

**Trader (Bob) Buys Put:**
- Strike: $115,000 (4.17% OTM)
- Notional: 1 BTC
- Moneyness: 0.958 → 57.5% implied vol
- Premium: ~0.06 WETH = 7,200 USDC
- Collateral locked: 115,000 USDC

**Settlement at Expiry:**

**Case 1: BTC at $110,000 (ITM by $5,000)**
- Intrinsic value: $115k - $110k = $5k
- Bob receives: 5,000 USDC
- Alice loses: 5,000 USDC from collateral
- **Bob profit**: $5,000 - $7,200 = -$2,200 loss
- **Alice profit**: $7,200 - $5,000 = $2,200 profit

**Case 2: BTC at $118,000 (OTM)**
- Intrinsic value: 0
- Alice keeps: 115,000 USDC collateral + 7,200 USDC premium
- **Bob profit**: -$7,200 (premium paid)
- **Alice profit**: $7,200 (100% of premium)

## Security Considerations

1. **No Reentrancy**: Uses OpenZeppelin `ReentrancyGuard`
2. **SafeERC20**: All token transfers use `safeTransfer`/`safeTransferFrom`
3. **Utilization Caps**: Cannot buy options if utilization would exceed 98%
4. **Share Accounting**: Proportional withdrawal prevents LP griefing
5. **Slippage Protection**: `maxPremium` parameter protects traders

## Known Limitations (PoC)

1. **Hardcoded BTC price** ($120k) - MUST use Chainlink oracle in production
2. **Static volatility table** - Should adapt to market conditions
3. **Single expiry** - Each deployment has fixed expiry timestamp
4. **Manual settlement price** - Should use oracle at expiry
5. **No early exercise** - European-style only (not American)

## Production Deployment Checklist

- [ ] Integrate Chainlink BTC/USD oracle for spot price
- [ ] Implement oracle-based settlement at expiry
- [ ] Add adaptive volatility based on realized vol
- [ ] Support multiple expiry dates per deployment
- [ ] Add circuit breakers for extreme price moves
- [ ] Full security audit by Trail of Bits / OpenZeppelin
- [ ] Governance for parameter adjustments
