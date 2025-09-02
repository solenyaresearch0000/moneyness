// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "./DecimalMath.sol";
import "./SignedDecimalMath.sol";
import "./BlackScholes.sol";

/**
 * @title SVIPricing
 * @notice SVI (Stochastic Volatility Inspired) volatility surface implementation
 * @dev w(k) = a + b * (rho * (k - m) + sqrt((k - m)^2 + sigma^2))
 */
library SVIPricing {
    using DecimalMath for uint256;
    using SignedDecimalMath for int256;

    struct SVIParams {
        int256 a; // Base variance level
        int256 b; // Variance scale
        int256 rho; // Rotation/skew parameter
        int256 m; // Horizontal shift
        int256 sigma; // ATM curvature
    }

    /**
     * @notice Calculate option premium using SVI model
     * @param spot Current spot price
     * @param strike Strike price
     * @param expiry Expiry timestamp
     * @param params SVI parameters
     * @param isCall True for call, false for put
     * @param amount Option amount
     * @return premium Total premium in ETH
     */
    function calculatePremium(
        uint256 spot,
        uint256 strike,
        uint256 expiry,
        SVIParams memory params,
        bool isCall,
        uint256 amount
    ) internal view returns (uint256 premium) {
        require(expiry > block.timestamp, "Expired");

        // Time to expiry in years
        uint256 tau = ((expiry - block.timestamp) * DecimalMath.UNIT) /
            365 days;

        // Calculate implied volatility from SVI
        uint256 iv = calculateSVIVolatility(spot, strike, tau, params);

        // Calculate option price using Black-Scholes
        uint256 optionPrice = BlackScholes.blackScholesPrice(
            spot,
            strike,
            tau,
            iv,
            isCall
        );

        // Scale by amount
        premium = optionPrice.multiplyDecimal(amount);
    }

    /**
     * @notice Calculate implied volatility from SVI parameters
     * @param spot Spot price
     * @param strike Strike price
     * @param tau Time to expiry (annualized)
     * @param params SVI parameters
     * @return Implied volatility
     */
    function calculateSVIVolatility(
        uint256 spot,
        uint256 strike,
        uint256 tau,
        SVIParams memory params
    ) internal pure returns (uint256) {
        // Log-moneyness: k = ln(K/S)
        int256 k = BlackScholes.ln(strike.divideDecimal(spot));

        // SVI formula: w(k) = a + b * (rho * (k - m) + sqrt((k - m)^2 + sigma^2))
        int256 km = k - params.m;
        int256 km2 = km.multiplyDecimal(km);
        int256 sigma2 = params.sigma.multiplyDecimal(params.sigma);

        // sqrt((k - m)^2 + sigma^2)
        uint256 sqrtTerm = BlackScholes.sqrt(
            SignedDecimalMath.abs(km2 + sigma2)
        );

        // rho * (k - m) + sqrt(...)
        int256 innerTerm = params.rho.multiplyDecimal(km) + int256(sqrtTerm);

        // w = a + b * innerTerm
        int256 w = params.a + params.b.multiplyDecimal(innerTerm);

        // Ensure w is positive (variance must be positive)
        require(w > 0, "Invalid SVI parameters");

        // Total implied variance = w
        // Implied volatility = sqrt(w / tau)
        return BlackScholes.sqrt(uint256(w).divideDecimal(tau));
    }

    /**
     * @notice Calculate dynamic spread based on pool utilization
     * @param totalLiquidity Total liquidity in pool
     * @param availableLiquidity Available liquidity
     * @param strikeExposure Current exposure at this strike
     * @return spread Spread in basis points
     */
    function calculateDynamicSpread(
        uint256 totalLiquidity,
        uint256 availableLiquidity,
        int256 strikeExposure
    ) internal pure returns (uint256 spread) {
        // Base spread: 0.5%
        spread = 50;

        // Utilization spread (0-100%)
        if (totalLiquidity > 0) {
            uint256 utilization = ((totalLiquidity - availableLiquidity) *
                DecimalMath.UNIT) / totalLiquidity;
            // Quadratic increase: at 50% util adds 25bp, at 100% util adds 100bp
            spread +=
                (utilization * utilization) /
                ((100 * DecimalMath.UNIT) / 10000);
        }

        // Strike concentration spread
        if (totalLiquidity > 0) {
            uint256 exposureRatio = (SignedDecimalMath.abs(strikeExposure) *
                DecimalMath.UNIT) / totalLiquidity;
            // Linear increase: 1% exposure adds 1bp
            spread += (exposureRatio * 100) / DecimalMath.UNIT;
        }

        return spread;
    }
}
