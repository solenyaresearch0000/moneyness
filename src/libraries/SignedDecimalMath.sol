// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * @title SignedDecimalMath
 * @notice Signed decimal math operations with 18 decimal precision
 */
library SignedDecimalMath {
    int256 internal constant UNIT = 1e18;

    function unit() internal pure returns (int256) {
        return UNIT;
    }

    function multiplyDecimal(
        int256 x,
        int256 y
    ) internal pure returns (int256) {
        return (x * y) / UNIT;
    }

    function divideDecimal(int256 x, int256 y) internal pure returns (int256) {
        return (x * UNIT) / y;
    }

    function abs(int256 x) internal pure returns (uint256) {
        return uint256(x < 0 ? -x : x);
    }

    function min(int256 a, int256 b) internal pure returns (int256) {
        return a < b ? a : b;
    }

    function max(int256 a, int256 b) internal pure returns (int256) {
        return a > b ? a : b;
    }
}
