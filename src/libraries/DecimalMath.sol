// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * @title DecimalMath
 * @notice Decimal math operations with 18 decimal precision
 */
library DecimalMath {
    uint256 internal constant UNIT = 1e18;

    function unit() internal pure returns (uint256) {
        return UNIT;
    }

    function multiplyDecimal(
        uint256 x,
        uint256 y
    ) internal pure returns (uint256) {
        return (x * y) / UNIT;
    }

    function divideDecimal(
        uint256 x,
        uint256 y
    ) internal pure returns (uint256) {
        return (x * UNIT) / y;
    }

    function divideDecimalRound(
        uint256 x,
        uint256 y
    ) internal pure returns (uint256) {
        return (x * UNIT + y / 2) / y;
    }

    function multiplyDecimalRound(
        uint256 x,
        uint256 y
    ) internal pure returns (uint256) {
        return (x * y + UNIT / 2) / UNIT;
    }

    /**
     * @notice Square root with 18 decimal precision
     * @param x Input value (with 18 decimals)
     * @return Square root of x (with 18 decimals)
     */
    function sqrt(uint256 x) internal pure returns (uint256) {
        if (x == 0) return 0;
        
        // Initial guess: use built-in sqrt for the integer part
        uint256 z = (sqrt(x / UNIT) + 1) * UNIT;
        
        // Newton's method: z_n+1 = (z_n + x/z_n) / 2
        uint256 lastZ;
        do {
            lastZ = z;
            z = (z + divideDecimal(x, z)) / 2;
        } while (z != lastZ && z != lastZ - 1 && z != lastZ + 1);
        
        return z;
    }
}
