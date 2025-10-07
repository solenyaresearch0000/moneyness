// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "./DecimalMath.sol";

/**
 * @title VolatilityOracle
 * @notice Pre-computed volatility lookup table (NO ORACLE NEEDED)
 * @dev Uses fixed volatilities calibrated from BTC historical data
 *      Avoids expensive on-chain SVI calculations
 */
library VolatilityOracle {
    using DecimalMath for uint256;

    /**
     * @notice Get implied volatility for a given strike/spot ratio
     * @dev Pre-computed from SVI model with adjusted parameters (Solution 1)
     *      Moneyness = Strike/Spot (e.g., 0.9 = 10% OTM put, 1.1 = 10% OTM call)
     * @param moneyness Strike/Spot ratio (18 decimals, 1.0 = 1e18)
     * @param timeToExpiry Seconds until expiry
     * @return impliedVol Annualized volatility (18 decimals)
     */
    function getImpliedVolatility(
        uint256 moneyness,
        uint256 timeToExpiry
    ) internal pure returns (uint256 impliedVol) {
        // Base volatility (increased 2-3x per AMM_ANALYSIS_RESULTS.md)
        // Bitcoin 43.6% realized vol → use 45-50% for safety
        uint256 atmVol = 50e16; // 50% = 0.50 with 18 decimals

        // Volatility smile lookup (moneyness → vol multiplier)
        // Based on SVI params: a=0.15, b=0.5, sigma=0.3
        if (moneyness < 850e15) {
            // Deep OTM puts (K/S < 0.85): +40% vol
            impliedVol = atmVol.multiplyDecimal(1.4e18);
        } else if (moneyness < 900e15) {
            // OTM puts (0.85 <= K/S < 0.90): +25% vol
            impliedVol = atmVol.multiplyDecimal(1.25e18);
        } else if (moneyness < 950e15) {
            // Slightly OTM puts (0.90 <= K/S < 0.95): +15% vol
            impliedVol = atmVol.multiplyDecimal(1.15e18);
        } else if (moneyness < 1050e15) {
            // ATM region (0.95 <= K/S < 1.05): base vol
            impliedVol = atmVol;
        } else if (moneyness < 1100e15) {
            // Slightly OTM calls (1.05 <= K/S < 1.10): +10% vol
            impliedVol = atmVol.multiplyDecimal(1.10e18);
        } else if (moneyness < 1150e15) {
            // OTM calls (1.10 <= K/S < 1.15): +15% vol
            impliedVol = atmVol.multiplyDecimal(1.15e18);
        } else {
            // Deep OTM calls (K/S >= 1.15): +25% vol
            impliedVol = atmVol.multiplyDecimal(1.25e18);
        }

        // Adjust for time decay (shorter expiry = higher vol)
        // Vol = baseVol * sqrt(30 days / timeToExpiry)
        if (timeToExpiry < 30 days) {
            uint256 timeFactor = (30 days * DecimalMath.UNIT) / timeToExpiry;
            uint256 sqrtTimeFactor = DecimalMath.sqrt(timeFactor);
            impliedVol = impliedVol.multiplyDecimal(sqrtTimeFactor);

            // Cap at 150% vol to prevent excessive premiums
            if (impliedVol > 150e16) {
                impliedVol = 150e16;
            }
        }
    }

    /**
     * @notice Calculate dynamic fee multiplier (Solution 3)
     * @param utilization Pool utilization (18 decimals, 0-1e18)
     * @return multiplier Fee multiplier (18 decimals, 1.0 = 1e18)
     */
    function getDynamicFeeMultiplier(
        uint256 utilization
    ) internal pure returns (uint256 multiplier) {
        // 0-40% utilization: 1.0x
        if (utilization < 40e16) {
            return 1.0e18;
        }
        // 40-60% utilization: 1.2x
        else if (utilization < 60e16) {
            return 1.2e18;
        }
        // 60-80% utilization: 1.5x
        else if (utilization < 80e16) {
            return 1.5e18;
        }
        // 80-100% utilization: 2.0x
        else {
            return 2.0e18;
        }
    }

    /**
     * @notice Get BTC spot price (HARDCODED - no oracle)
     * @dev In production, replace with Chainlink oracle
     * @return Spot price in USD (18 decimals)
     */
    function getBTCSpotPrice() internal pure returns (uint256) {
        return 120_000e18; // $120,000 per BTC
    }
}
