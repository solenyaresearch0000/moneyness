// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "./DecimalMath.sol";
import "./SignedDecimalMath.sol";

/**
 * @title BlackScholes
 * @notice Black-Scholes option pricing model implementation
 */
library BlackScholes {
    using DecimalMath for uint256;
    using SignedDecimalMath for int256;

    uint256 private constant UNIT = 1e18;
    uint256 private constant HALF_UNIT = 5e17;
    
    /**
     * @notice Calculate Black-Scholes option price
     * @param spot Current spot price
     * @param strike Strike price
     * @param tau Time to expiry (annualized)
     * @param volatility Implied volatility
     * @param isCall True for call, false for put
     * @return Option price
     */
    function blackScholesPrice(
        uint256 spot,
        uint256 strike,
        uint256 tau,
        uint256 volatility,
        bool isCall
    ) internal pure returns (uint256) {
        // For very small time to expiry, return intrinsic value
        if (tau < 1e12) {
            if (isCall) {
                return spot > strike ? spot - strike : 0;
            } else {
                return strike > spot ? strike - spot : 0;
            }
        }

        // Calculate d1 and d2
        uint256 sqrtTau = sqrt(tau);
        uint256 volSqrtTau = volatility.multiplyDecimal(sqrtTau);
        
        // ln(S/K)
        int256 lnSK = ln(spot.divideDecimal(strike));
        
        // (volatility^2 / 2) * tau
        uint256 halfVolSquaredTau = volatility.multiplyDecimal(volatility).multiplyDecimal(tau) / 2;
        
        // d1 = (ln(S/K) + (volatility^2/2) * tau) / (volatility * sqrt(tau))
        int256 d1 = (lnSK + int256(halfVolSquaredTau)).divideDecimal(int256(volSqrtTau));
        
        // d2 = d1 - volatility * sqrt(tau)
        int256 d2 = d1 - int256(volSqrtTau);
        
        // Calculate option price
        if (isCall) {
            // Call: S * N(d1) - K * N(d2)
            uint256 nd1 = cumulativeNormalDistribution(d1);
            uint256 nd2 = cumulativeNormalDistribution(d2);
            uint256 spotValue = spot.multiplyDecimal(nd1);
            uint256 strikeValue = strike.multiplyDecimal(nd2);
            return spotValue > strikeValue ? spotValue - strikeValue : 0;
        } else {
            // Put: K * N(-d2) - S * N(-d1)
            uint256 nNegD1 = cumulativeNormalDistribution(-d1);
            uint256 nNegD2 = cumulativeNormalDistribution(-d2);
            uint256 strikeValue = strike.multiplyDecimal(nNegD2);
            uint256 spotValue = spot.multiplyDecimal(nNegD1);
            return strikeValue > spotValue ? strikeValue - spotValue : 0;
        }
    }

    /**
     * @notice Natural logarithm with 18 decimal precision
     * @param x Input value (with 18 decimals)
     * @return Natural logarithm of x (with 18 decimals)
     */
    function ln(uint256 x) internal pure returns (int256) {
        require(x > 0, "ln: x must be positive");
        
        // Scale x to be around 1e18 for better precision
        int256 scale = 0;
        while (x >= 2 * UNIT) {
            x = x / 2;
            scale++;
        }
        while (x < UNIT / 2) {
            x = x * 2;
            scale--;
        }
        
        // Now x is in [0.5, 2)
        // Use Taylor series around 1: ln(1+y) = y - y^2/2 + y^3/3 - ...
        int256 y = int256(x) - int256(UNIT);
        int256 result = y;
        int256 term = y;
        
        // Calculate more terms for better precision
        for (uint256 i = 2; i <= 8; i++) {
            term = term.multiplyDecimal(y);
            if (i % 2 == 0) {
                result = result - term / int256(i);
            } else {
                result = result + term / int256(i);
            }
        }
        
        // Add back the scale factor (ln(2) ≈ 0.693147180559945309)
        int256 ln2 = 693147180559945309;
        result = result + scale.multiplyDecimal(ln2);
        
        return result;
    }

    /**
     * @notice Square root with 18 decimal precision
     * @param x Input value (with 18 decimals)
     * @return Square root of x (with 18 decimals)
     */
    function sqrt(uint256 x) internal pure returns (uint256) {
        if (x == 0) return 0;
        if (x == UNIT) return UNIT;
        
        // Initial guess using Babylonian method
        uint256 z = x;
        
        // Newton's method: z_n+1 = (z_n + x/z_n) / 2
        uint256 lastZ;
        do {
            lastZ = z;
            z = (z + x.divideDecimal(z)) / 2;
        } while (z != lastZ && z != lastZ - 1 && z != lastZ + 1);
        
        return z;
    }

    /**
     * @notice Cumulative normal distribution function
     * @param x Input value (with 18 decimals)
     * @return N(x) (with 18 decimals)
     */
    function cumulativeNormalDistribution(int256 x) internal pure returns (uint256) {
        // For extreme values
        if (x < -6 * int256(UNIT)) return 0;
        if (x > 6 * int256(UNIT)) return UNIT;
        
        // Use approximation: N(x) ≈ 0.5 * (1 + erf(x/sqrt(2)))
        // For simplicity, use a polynomial approximation
        
        // First, get the absolute value
        uint256 absX = SignedDecimalMath.abs(x);
        
        // Polynomial approximation for the error function
        // This is a simplified version - in production, use more terms
        uint256 t = UNIT.divideDecimal(UNIT + (319381530 * absX) / UNIT);
        uint256 t2 = t.multiplyDecimal(t);
        uint256 t3 = t2.multiplyDecimal(t);
        uint256 t4 = t3.multiplyDecimal(t);
        uint256 t5 = t4.multiplyDecimal(t);
        
        // Coefficients for the approximation
        uint256 a1 = 254829592;
        uint256 a2 = 284496736;
        uint256 a3 = 1421413741;
        uint256 a4 = 1453152027;
        uint256 a5 = 1061405429;
        
        // Calculate the approximation safely to avoid underflow
        uint256 term1 = a1.multiplyDecimal(t);
        uint256 term2 = a2.multiplyDecimal(t2);
        uint256 term3 = a3.multiplyDecimal(t3);
        uint256 term4 = a4.multiplyDecimal(t4);
        uint256 term5 = a5.multiplyDecimal(t5);
        
        // Calculate: term1 - term2 + term3 - term4 + term5
        uint256 polynomial;
        if (term1 >= term2) {
            polynomial = term1 - term2;
        } else {
            polynomial = 0;
        }
        polynomial += term3;
        if (polynomial >= term4) {
            polynomial -= term4;
        } else {
            polynomial = 0;
        }
        polynomial += term5;
        
        uint256 expTerm = exp(absX.multiplyDecimal(absX));
        uint256 approxTerm = polynomial.multiplyDecimal(expTerm);
        uint256 erf = UNIT > approxTerm ? UNIT - approxTerm : 0;
        
        // Convert to CDF
        uint256 result = (UNIT + erf) / 2;
        
        // If x is negative, return 1 - result (safely)
        if (x < 0) {
            result = UNIT > result ? UNIT - result : 0;
        }
        
        return result;
    }

    /**
     * @notice Exponential function e^(-x) for positive x
     * @param x Input value (with 18 decimals)
     * @return e^(-x) (with 18 decimals)
     */
    function exp(uint256 x) internal pure returns (uint256) {
        // For large x, e^(-x) is very small
        if (x > 20 * UNIT) return 0;
        
        // Use Taylor series: e^(-x) = 1 - x + x^2/2! - x^3/3! + ...
        uint256 result = UNIT;
        uint256 term = UNIT;
        
        for (uint256 i = 1; i <= 20; i++) {
            term = term.multiplyDecimal(x) / i;
            if (i % 2 == 1) {
                result = result > term ? result - term : 0;
            } else {
                result = result + term;
            }
            
            // Early exit if term becomes negligible
            if (term < 1e10) break;
        }
        
        return result;
    }
}
