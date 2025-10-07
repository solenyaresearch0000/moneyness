// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Script.sol";
import "../src/MoneynessAMM.sol";
import "../test/MoneynessAMM.t.sol"; // For MockERC20

/**
 * @title Deploy
 * @notice Foundry deployment script for Base Sepolia
 * @dev Run: forge script script/Deploy.s.sol --rpc-url $BASE_SEPOLIA_RPC --broadcast --verify
 */
contract Deploy is Script {
    // Base Sepolia addresses (will create mocks if not using real tokens)
    address constant WETH_BASE_SEPOLIA = address(0); // Set to 0 to deploy mock
    address constant USDC_BASE_SEPOLIA = address(0); // Set to 0 to deploy mock

    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        console.log("Deploying from:", deployer);
        console.log("Deployer balance:", deployer.balance);

        vm.startBroadcast(deployerPrivateKey);

        // Step 1: Deploy or use existing WETH
        address wethAddress;
        if (WETH_BASE_SEPOLIA == address(0)) {
            console.log("Deploying Mock WETH...");
            MockERC20 weth = new MockERC20("Wrapped ETH", "WETH", 18);
            wethAddress = address(weth);
            console.log("Mock WETH deployed at:", wethAddress);
        } else {
            wethAddress = WETH_BASE_SEPOLIA;
            console.log("Using existing WETH at:", wethAddress);
        }

        // Step 2: Deploy or use existing USDC
        address usdcAddress;
        if (USDC_BASE_SEPOLIA == address(0)) {
            console.log("Deploying Mock USDC...");
            MockERC20 usdc = new MockERC20("USD Coin", "USDC", 6);
            usdcAddress = address(usdc);
            console.log("Mock USDC deployed at:", usdcAddress);
        } else {
            usdcAddress = USDC_BASE_SEPOLIA;
            console.log("Using existing USDC at:", usdcAddress);
        }

        // Step 3: Deploy MoneynessAMM
        console.log("Deploying MoneynessAMM...");
        uint256 expiry = block.timestamp + 30 days; // 30-day expiry
        MoneynessAMM amm = new MoneynessAMM(wethAddress, usdcAddress, expiry);
        console.log("MoneynessAMM deployed at:", address(amm));
        console.log("Expiry timestamp:", expiry);

        // Step 4: Transfer ownership to deployer (already owner)
        console.log("AMM Owner:", amm.owner());

        vm.stopBroadcast();

        // Print deployment summary
        console.log("\n=== DEPLOYMENT SUMMARY ===");
        console.log("Network: Base Sepolia");
        console.log("Deployer:", deployer);
        console.log("WETH:", wethAddress);
        console.log("USDC:", usdcAddress);
        console.log("MoneynessAMM:", address(amm));
        console.log("Expiry:", expiry);
        console.log("Max Utilization:", amm.MAX_UTILIZATION());
        console.log("\n=== NEXT STEPS ===");
        console.log("Mint tokens, approve AMM, deposit liquidity");
        console.log("USDC address:", usdcAddress);
        console.log("AMM address:", address(amm));
    }
}

