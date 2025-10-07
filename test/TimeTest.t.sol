// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";

contract TimeTest is Test {
    
    function testTimeCalculation() public {
        uint256 expiry = 1767139200; // December 31, 2025
        uint256 currentTime = block.timestamp;
        
        console.log("Current time:", currentTime);
        console.log("Expiry:", expiry);
        console.log("Time diff (seconds):", expiry - currentTime);
        console.log("Time diff (days):", (expiry - currentTime) / 86400);
        
        // Calculate tau as used in SVIPricing
        uint256 tau = ((expiry - currentTime) * 1e18) / 365 days;
        console.log("Tau (time to expiry):", tau);
        console.log("Tau as decimal years:", tau / 1e18);
    }
}