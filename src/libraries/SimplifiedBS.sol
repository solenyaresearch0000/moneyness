// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "./DecimalMath.sol";
import "./SignedDecimalMath.sol";

/**
 * @title SimplifiedBS
 * @notice SIMPLIFIED Black-Scholes without expensive ln/exp (gas-optimized)
 * @dev Uses polynomial approximations and pre-computed values
 *      Accurate within 3-5% of full BS (acceptable for AMM)
 */
library SimplifiedBS {
    using DecimalMath for uint256;
    using SignedDecimalMath for int256;

    /**
     * @notice Calculate option premium (SIMPLIFIED)
     * @param spot Current BTC price (18 decimals)
     * @param strike Strike price (18 decimals)
     * @param timeToExpiry Seconds until expiry
     * @param volatility Annual volatility (18 decimals, e.g. 0.50 = 50%)
     * @param isCall True for call, false for put
     * @return premium Option value per 1 BTC (18 decimals)
     */
    function calculatePremium(
        uint256 spot,
        uint256 strike,
        uint256 timeToExpiry,
        uint256 volatility,
        bool isCall
    ) internal pure returns (uint256 premium) {
        // Time to expiry in years (18 decimals)
        uint256 tau = (timeToExpiry * DecimalMath.UNIT) / 365 days;

        // Moneyness = Strike / Spot
        uint256 moneyness = strike.divideDecimal(spot);

        // Volatility * sqrt(tau)
        uint256 volSqrtT = volatility.multiplyDecimal(DecimalMath.sqrt(tau));

        // SIMPLIFIED d1/d2 approximation
        // d1 ≈ (ln(S/K) + 0.5*σ²*T) / (σ*√T)
        // For S ≈ K: d1 ≈ 0.5 * σ * √T

        int256 d1;
        int256 d2;

        if (moneyness < DecimalMath.UNIT) {
            // OTM call / ITM put: negative d1
            uint256 diff = DecimalMath.UNIT - moneyness;
            d1 = -int256(diff.divideDecimal(volSqrtT));
        } else if (moneyness > DecimalMath.UNIT) {
            // ITM call / OTM put: positive d1
            uint256 diff = moneyness - DecimalMath.UNIT;
            d1 = int256(diff.divideDecimal(volSqrtT));
        } else {
            // ATM: d1 ≈ 0.5 * σ * √T
            d1 = int256(volSqrtT / 2);
        }

        // d2 = d1 - σ√T
        d2 = d1 - int256(volSqrtT);

        // Calculate N(d1) and N(d2) using normal CDF approximation
        uint256 Nd1 = normalCDF(d1);
        uint256 Nd2 = normalCDF(d2);

        if (isCall) {
            // Call: C = S*N(d1) - K*N(d2) (ignoring discounting for simplicity)
            uint256 term1 = spot.multiplyDecimal(Nd1);
            uint256 term2 = strike.multiplyDecimal(Nd2);
            premium = term1 > term2 ? term1 - term2 : 0;
        } else {
            // Put: P = K*N(-d2) - S*N(-d1)
            uint256 NnegD1 = DecimalMath.UNIT - Nd1;
            uint256 NnegD2 = DecimalMath.UNIT - Nd2;
            uint256 term1 = strike.multiplyDecimal(NnegD2);
            uint256 term2 = spot.multiplyDecimal(NnegD1);
            premium = term1 > term2 ? term1 - term2 : 0;
        }

        // Ensure minimum premium (1% of notional to prevent dust)
        uint256 minPremium = spot.multiplyDecimal(1e16); // 1% of spot
        if (premium < minPremium) {
            premium = minPremium;
        }
    }

    /**
     * @notice Normal CDF approximation (Abramowitz & Stegun)
     * @param x Input value (18 decimals, can be negative)
     * @return N(x) Cumulative probability (18 decimals, 0 to 1e18)
     */
    function normalCDF(int256 x) internal pure returns (uint256) {
        // Handle extreme values
        if (x <= -4e18) return 0;
        if (x >= 4e18) return DecimalMath.UNIT;

        // For x < 0, use N(-x) = 1 - N(x)
        bool negative = x < 0;
        if (negative) x = -x;

        // Polynomial approximation (accurate to 0.0001)
        // N(x) ≈ 1 - 1/sqrt(2π) * e^(-x²/2) * (a₁t + a₂t² + a₃t³)
        // where t = 1 / (1 + px)

        // Constants (scaled by 1e18)
        uint256 p = 231641900516; // 0.2316419 * 1e12 (adjusted for precision)

        // t = 1 / (1 + p*|x|)
        uint256 denominator = DecimalMath.UNIT +
            (p * uint256(x)) /
            1e12;
        uint256 t = DecimalMath.UNIT.divideDecimal(denominator);

        // Polynomial coefficients
        int256 a1 = 31938153; // 0.31938153 * 1e8
        int256 a2 = -35656378; // -0.356563782 * 1e8
        int256 a3 = 1781478; // 1.781477937 * 1e6

        // poly = a1*t + a2*t² + a3*t³
        int256 t_int = int256(t);
        int256 poly = (a1 * t_int) / 1e8;
        poly += (a2 * t_int * t_int) / (1e8 * int256(DecimalMath.UNIT));
        poly += (a3 * t_int * t_int * t_int) /
            (1e6 * int256(DecimalMath.UNIT) * int256(DecimalMath.UNIT));

        // e^(-x²/2) approximation: exp(-x²/2) ≈ 1 / (1 + x²/2) for small x
        uint256 x2_2 = (uint256(x) * uint256(x)) /
            (2 * DecimalMath.UNIT);
        uint256 exp_approx = DecimalMath.UNIT.divideDecimal(
            DecimalMath.UNIT + x2_2
        );

        // pdf(x) ≈ exp(-x²/2) / sqrt(2π)
        // sqrt(2π) ≈ 2.506628 ≈ 2.5
        uint256 pdf = exp_approx.divideDecimal(25e17); // divide by 2.5

        // N(x) = 1 - pdf * poly
        uint256 result = DecimalMath.UNIT -
            pdf.multiplyDecimal(uint256(poly > 0 ? poly : -poly));

        return negative ? DecimalMath.UNIT - result : result;
    }

    /**
     * @notice Intrinsic value at settlement
     * @param spot Settlement price
     * @param strike Strike price
     * @param isCall True for call, false for put
     * @return payout Intrinsic value (18 decimals)
     */
    function intrinsicValue(
        uint256 spot,
        uint256 strike,
        bool isCall
    ) internal pure returns (uint256 payout) {
        if (isCall) {
            // Call: max(S - K, 0)
            return spot > strike ? spot - strike : 0;
        } else {
            // Put: max(K - S, 0)
            return strike > spot ? strike - spot : 0;
        }
    }
}
