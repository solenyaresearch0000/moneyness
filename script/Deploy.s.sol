// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Script.sol";
import "../src/OptionsAMM.sol";

contract DeployScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address usdcAddress = vm.envAddress("USDC_ADDRESS");
        
        vm.startBroadcast(deployerPrivateKey);
        
        OptionsAMM amm = new OptionsAMM(usdcAddress);
        
        console.log("OptionsAMM deployed at:", address(amm));
        console.log("USDC address:", usdcAddress);
        console.log("ETH Price:", amm.ETH_PRICE());
        console.log("Expiry:", amm.EXPIRY());
        
        vm.stopBroadcast();
    }
}

