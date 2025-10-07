// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../src/OptionsAMM.sol";

contract MockUSDC {
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    
    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }
    
    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }
    
    function transfer(address to, uint256 amount) external returns (bool) {
        require(balanceOf[msg.sender] >= amount, "Insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
    
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(balanceOf[from] >= amount, "Insufficient balance");
        require(allowance[from][msg.sender] >= amount, "Insufficient allowance");
        
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        allowance[from][msg.sender] -= amount;
        
        return true;
    }
    
    function decimals() external pure returns (uint8) {
        return 6;
    }
}

contract OptionsAMMTest is Test {
    OptionsAMM public amm;
    MockUSDC public usdc;
    
    address public alan = address(0x1);  // LP
    address public leo = address(0x2);   // Call buyer
    address public john = address(0x3);  // Put buyer
    
    function setUp() public {
        usdc = new MockUSDC();
        amm = new OptionsAMM(address(usdc));
        
        // Fund accounts (increased funding for testing)
        vm.deal(alan, 10 ether);
        vm.deal(leo, 5 ether); // Increased for high premium
        vm.deal(john, 5 ether); // Increased for high premium
        
        usdc.mint(alan, 25000e6);  // 25,000 USDC
        usdc.mint(leo, 1000e6);
        usdc.mint(john, 1000e6);
    }
    
    function testScenario() public {
        // Alan adds liquidity (1 ETH + 2500 USDC)
        vm.startPrank(alan);
        usdc.approve(address(amm), 2500e6);
        amm.addLiquidity{value: 1 ether}(2500e6);
        
        (uint256 totalEth, uint256 totalUsdc,,,,) = amm.getPoolInfo();
        assertEq(totalEth, 1 ether);
        assertEq(totalUsdc, 2500e6);
        vm.stopPrank();
        
        // Leo buys a call at 2500 strike (converted to 18 decimals)
        vm.startPrank(leo);
        (uint256 callPremium,) = amm.getQuote(2500e18, 1 ether, true);
        console.log("Call premium (in ETH):", callPremium);
        console.log("Call premium (in USD):", (callPremium * 2500) / 1e18);
        
        uint256 callTokenId = amm.buyOption{value: callPremium}(2500e18, 1 ether, true, callPremium);
        assertEq(amm.ownerOf(callTokenId), leo);
        vm.stopPrank();
        
        // John buys a put at 2500 strike (converted to 18 decimals)
        vm.startPrank(john);
        (uint256 putPremium,) = amm.getQuote(2500e18, 1 ether, false);
        console.log("Put premium (in ETH):", putPremium);
        console.log("Put premium (in USD):", (putPremium * 2500) / 1e18);
        
        uint256 putTokenId = amm.buyOption{value: putPremium}(2500e18, 1 ether, false, putPremium);
        assertEq(amm.ownerOf(putTokenId), john);
        vm.stopPrank();
        
        // Check pool state after options sold
        uint256 availEth;
        uint256 availUsdc;
        (totalEth, totalUsdc, availEth, availUsdc,,) = amm.getPoolInfo();
        console.log("Pool ETH total:", totalEth);
        console.log("Pool ETH available:", availEth);
        console.log("Pool USDC total:", totalUsdc);
        console.log("Pool USDC available:", availUsdc);
        
        // Fast forward to expiry
        vm.warp(amm.EXPIRY() + 1);
        
        // Scenario: ETH price is still $2500 at expiry (both options expire worthless)
        // In real implementation, you'd update the price oracle here
        
        // Exercise options (both should be worthless at 2500)
        vm.prank(leo);
        amm.exerciseOption(callTokenId);
        
        vm.prank(john);
        amm.exerciseOption(putTokenId);
        
        // Check final pool state
        (totalEth, totalUsdc, availEth, availUsdc,,) = amm.getPoolInfo();
        console.log("\nFinal pool state:");
        console.log("ETH:", totalEth);
        console.log("USDC:", totalUsdc);
        
        // Alan should have earned both premiums
        (uint256 shares, uint256 initialEth, uint256 initialUsdc,) = amm.lpPositions(alan);
        console.log("\nAlan's position:");
        console.log("Shares:", shares);
        console.log("Initial ETH:", initialEth);
        console.log("Initial USDC:", initialUsdc);
    }
    
    function testCallITM() public {
        // Setup: Alan provides liquidity
        vm.startPrank(alan);
        usdc.approve(address(amm), 2500e6);
        amm.addLiquidity{value: 1 ether}(2500e6);
        vm.stopPrank();
        
        // Leo buys call at 2300 strike (ITM if price stays at 2500)
        vm.startPrank(leo);
        (uint256 premium,) = amm.getQuote(2300e18, 1 ether, true);
        uint256 tokenId = amm.buyOption{value: premium}(2300e18, 1 ether, true, premium);
        
        // Fast forward and exercise
        vm.warp(amm.EXPIRY() + 1);
        
        uint256 balBefore = leo.balance;
        amm.exerciseOption(tokenId);
        uint256 balAfter = leo.balance;
        
        // Leo should receive (2500-2300)/2500 = 0.08 ETH
        uint256 expectedPayout = (200e18 * 1e18) / 2500e18; // 0.08 ETH
        assertEq(balAfter - balBefore, expectedPayout);
        vm.stopPrank();
    }
    
    function testPutITM() public {
        // Setup: Alan provides liquidity
        vm.startPrank(alan);
        usdc.approve(address(amm), 2500e6);
        amm.addLiquidity{value: 1 ether}(2500e6);
        vm.stopPrank();
        
        // John buys put at 2700 strike (ITM if price stays at 2500)
        vm.startPrank(john);
        (uint256 premium,) = amm.getQuote(2700e18, 1 ether, false);
        uint256 tokenId = amm.buyOption{value: premium}(2700e18, 1 ether, false, premium);
        
        // Fast forward and exercise
        vm.warp(amm.EXPIRY() + 1);
        
        uint256 balBefore = usdc.balanceOf(john);
        amm.exerciseOption(tokenId);
        uint256 balAfter = usdc.balanceOf(john);
        
        // John should receive 200 USDC (2700-2500) * 1 ETH
        assertEq(balAfter - balBefore, 200e6);
        vm.stopPrank();
    }
}
