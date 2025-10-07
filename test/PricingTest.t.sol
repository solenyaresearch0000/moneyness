// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../src/libraries/SVIPricing.sol";
import "../src/libraries/BlackScholes.sol";

contract PricingTest is Test {
    
    function testSVIVolatility() public {
        SVIPricing.SVIParams memory params = SVIPricing.SVIParams({
            a: 5e15, // 0.005 - Base variance 
            b: 20e15, // 0.02 - Variance scale
            rho: -300e15, // -0.3 - Negative skew
            m: 0, // 0 - Centered at ATM
            sigma: 100e15 // 0.1 - Smile curvature
        });
        
        uint256 spot = 2500e18;
        uint256 strike = 2500e18; // ATM
        uint256 tau = 365 days * 1e18 / 365 days; // 1 year in proper format
        
        uint256 iv = SVIPricing.calculateSVIVolatility(spot, strike, tau, params);
        console.log("Implied Volatility:", iv);
        console.log("IV as percentage:", iv * 100 / 1e18);
    }
    
    function testBlackScholesPrice() public {
        uint256 spot = 2500e18;
        uint256 strike = 2500e18;
        uint256 tau = 1e18; // 1 year
        uint256 volatility = 100e15; // 10% vol
        
        uint256 callPrice = BlackScholes.blackScholesPrice(spot, strike, tau, volatility, true);
        console.log("Call price:", callPrice);
        console.log("Call price as % of spot:", callPrice * 100 / spot);
    }
}