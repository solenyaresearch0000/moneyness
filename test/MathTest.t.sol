// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../src/libraries/BlackScholes.sol";

contract MathTest is Test {
    
    function testLnFunction() public {
        // Test ln(1) = 0
        int256 ln1 = BlackScholes.ln(1e18);
        console.log("ln(1):", ln1);
        
        // Test ln(S/K) for S=K (should be 0)
        uint256 spot = 2500e18;
        uint256 strike = 2500e18;
        int256 lnSK = BlackScholes.ln(spot * 1e18 / strike);
        console.log("ln(S/K) for S=K:", lnSK);
        
        // Test a realistic option pricing
        uint256 tau = 82191780821917808; // ~30/365 * 1e18
        uint256 volatility = 50e15; // 5% vol
        
        console.log("Time to expiry (years):", tau / 1e18);
        console.log("Time to expiry (tau):", tau);
        console.log("Volatility:", volatility);
        
        uint256 callPrice = BlackScholes.blackScholesPrice(spot, strike, tau, volatility, true);
        console.log("Call price:", callPrice);
        console.log("Call price in ETH:", callPrice / 1e18);
        console.log("Call price as % of spot:", callPrice * 100 / spot);
    }
}