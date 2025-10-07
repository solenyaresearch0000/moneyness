// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../src/MoneynessAMM.sol";
import "../src/libraries/DecimalMath.sol";
import "@openzeppelin/token/ERC20/ERC20.sol";

contract MockERC20 is ERC20 {
    uint8 private _decimals;

    constructor(
        string memory name,
        string memory symbol,
        uint8 decimals_
    ) ERC20(name, symbol) {
        _decimals = decimals_;
    }

    function decimals() public view override returns (uint8) {
        return _decimals;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract MoneynessAMMTest is Test {
    using DecimalMath for uint256;

    MoneynessAMM public amm;
    MockERC20 public weth;
    MockERC20 public usdc;

    address public lp1 = address(0x1);
    address public lp2 = address(0x2);
    address public trader1 = address(0x3);
    address public trader2 = address(0x4);

    uint256 constant EXPIRY = 30 days;

    function setUp() public {
        // Deploy mock tokens
        weth = new MockERC20("Wrapped ETH", "WETH", 18);
        usdc = new MockERC20("USD Coin", "USDC", 6);

        // Deploy AMM
        amm = new MoneynessAMM(
            address(weth),
            address(usdc),
            block.timestamp + EXPIRY
        );

        // Fund users
        weth.mint(lp1, 100e18); // 100 WETH
        weth.mint(lp2, 50e18); // 50 WETH
        usdc.mint(lp1, 1_000_000e6); // $1M USDC
        usdc.mint(lp2, 500_000e6); // $500k USDC
        usdc.mint(trader1, 100_000e6); // $100k USDC
        usdc.mint(trader2, 100_000e6); // $100k USDC

        // Approve AMM
        vm.prank(lp1);
        weth.approve(address(amm), type(uint256).max);
        vm.prank(lp1);
        usdc.approve(address(amm), type(uint256).max);

        vm.prank(lp2);
        weth.approve(address(amm), type(uint256).max);
        vm.prank(lp2);
        usdc.approve(address(amm), type(uint256).max);

        vm.prank(trader1);
        usdc.approve(address(amm), type(uint256).max);

        vm.prank(trader2);
        usdc.approve(address(amm), type(uint256).max);
    }

    //////////////
    // LP TESTS
    //////////////

    function test_LPDeposit() public {
        vm.prank(lp1);
        amm.depositLiquidity(10e18, 100_000e6); // 10 WETH + $100k USDC

        // Check shares were minted
        assertGt(amm.lpShares(lp1), 10e18); // Should be > 10 WETH worth

        (uint256 totalWeth, uint256 totalUsdc, , , uint256 totalShares) = amm.pool();
        assertEq(totalWeth, 10e18);
        assertEq(totalUsdc, 100_000e6);
        assertGt(totalShares, 0);
    }

    function test_LPWithdraw() public {
        // LP1 deposits
        vm.prank(lp1);
        amm.depositLiquidity(10e18, 100_000e6);

        uint256 shares = amm.lpShares(lp1);

        // Withdraw half
        vm.prank(lp1);
        amm.withdrawLiquidity(shares / 2);

        // Check balances
        assertEq(amm.lpShares(lp1), shares / 2);
        (uint256 totalWeth, uint256 totalUsdc, , , ) = amm.pool();
        assertApproxEqRel(totalWeth, 5e18, 0.01e18); // ~5 WETH remaining
        assertApproxEqRel(totalUsdc, 50_000e6, 0.01e18); // ~$50k remaining
    }

    function test_LPCannotWithdrawLockedCollateral() public {
        // LP1 deposits 10 WETH
        vm.prank(lp1);
        amm.depositLiquidity(10e18, 100_000e6);

        // Trader buys 5 BTC call (locks 5 WETH)
        vm.prank(trader1);
        amm.buyOption(125_000e18, true, 5e18, 100_000e6); // $125k strike, 5 BTC

        // LP1 tries to withdraw all shares (should fail)
        uint256 shares = amm.lpShares(lp1);
        vm.prank(lp1);
        vm.expectRevert("WETH over-utilized");
        amm.withdrawLiquidity(shares);
    }

    //////////////
    // TRADER TESTS
    //////////////

    function test_BuyCallOption() public {
        // LP deposits liquidity
        vm.prank(lp1);
        amm.depositLiquidity(10e18, 0);

        // Trader buys ATM call
        vm.prank(trader1);
        uint256 optionId = amm.buyOption(
            120_000e18, // $120k strike (ATM)
            true, // call
            1e18, // 1 BTC
            50_000e6 // max $50k premium
        );

        // Check option created
        (
            address buyer,
            uint256 strike,
            uint256 amount,
            bool isCall,
            uint256 premium,
            bool settled
        ) = amm.options(optionId);

        assertEq(buyer, trader1);
        assertEq(strike, 120_000e18);
        assertEq(amount, 1e18);
        assertTrue(isCall);
        assertGt(premium, 0);
        assertFalse(settled);

        // Check collateral locked
        (, , uint256 lockedWeth, , ) = amm.pool();
        assertEq(lockedWeth, 1e18); // 1 WETH locked
    }

    function test_BuyPutOption() public {
        // LP deposits USDC
        vm.prank(lp1);
        amm.depositLiquidity(0, 500_000e6); // $500k USDC

        // Trader buys OTM put
        vm.prank(trader1);
        uint256 optionId = amm.buyOption(
            110_000e18, // $110k strike (OTM put)
            false, // put
            1e18, // 1 BTC
            20_000e6 // max $20k premium
        );

        // Check option created
        (address buyer, uint256 strike, , bool isCall, , ) = amm.options(optionId);
        assertEq(buyer, trader1);
        assertEq(strike, 110_000e18);
        assertFalse(isCall);

        // Check collateral locked
        (, , , uint256 lockedUsdc, ) = amm.pool();
        assertGt(lockedUsdc, 0); // USDC locked
    }

    function test_PremiumIncreasesWithUtilization() public {
        // LP deposits 10 WETH
        vm.prank(lp1);
        amm.depositLiquidity(10e18, 0);

        // First option: low utilization
        uint256 premium1 = amm.quotePremium(120_000e18, true, 1e18);

        // Buy options to increase utilization
        vm.prank(trader1);
        amm.buyOption(120_000e18, true, 5e18, 200_000e6); // 50% utilized

        // Second quote: high utilization
        uint256 premium2 = amm.quotePremium(120_000e18, true, 1e18);

        // Premium should be higher (dynamic fee multiplier)
        assertGt(premium2, premium1);
    }

    function test_CannotExceedUtilizationCap() public {
        // LP deposits 10 WETH
        vm.prank(lp1);
        amm.depositLiquidity(10e18, 0);

        // Try to buy 10 BTC call (would be 100% utilization, max is 98%)
        vm.prank(trader1);
        vm.expectRevert("Insufficient WETH capacity");
        amm.buyOption(120_000e18, true, 10e18, 1_000_000e6);
    }

    //////////////
    // SETTLEMENT TESTS
    //////////////

    function test_SettleITMCall() public {
        // LP deposits
        vm.prank(lp1);
        amm.depositLiquidity(10e18, 0);

        // Trader buys call
        vm.prank(trader1);
        uint256 optionId = amm.buyOption(120_000e18, true, 1e18, 50_000e6);

        // Fast forward to expiry
        vm.warp(block.timestamp + EXPIRY + 1);

        // Settle at $130k (ITM by $10k)
        uint256 trader1BalanceBefore = weth.balanceOf(trader1);
        amm.settleOption(optionId, 130_000e18);

        // Trader should receive intrinsic value
        uint256 trader1BalanceAfter = weth.balanceOf(trader1);
        uint256 payout = trader1BalanceAfter - trader1BalanceBefore;

        // Payout should be ~$10k worth of WETH (10k/130k BTC ≈ 0.077 WETH)
        // Intrinsic = $130k - $120k = $10k, expressed in BTC terms
        assertGt(payout, 0);
        assertLt(payout, 1e18); // Should be < 1 WETH
    }

    function test_SettleOTMCall() public {
        // LP deposits
        vm.prank(lp1);
        amm.depositLiquidity(10e18, 0);

        // Trader buys call
        vm.prank(trader1);
        uint256 optionId = amm.buyOption(120_000e18, true, 1e18, 50_000e6);

        // Fast forward to expiry
        vm.warp(block.timestamp + EXPIRY + 1);

        // Settle at $115k (OTM)
        uint256 trader1BalanceBefore = weth.balanceOf(trader1);
        amm.settleOption(optionId, 115_000e18);

        // Trader should receive nothing
        assertEq(weth.balanceOf(trader1), trader1BalanceBefore);

        // LP keeps collateral and premium
        (uint256 totalWeth, , uint256 lockedWeth, , ) = amm.pool();
        assertEq(lockedWeth, 0); // Unlocked
        assertGt(totalWeth, 10e18); // Original 10 + premium
    }

    function test_LPProfitFromPremium() public {
        // LP deposits
        vm.prank(lp1);
        amm.depositLiquidity(10e18, 100_000e6);

        (uint256 wethBefore, uint256 usdcBefore, , , ) = amm.pool();

        // Trader buys options
        vm.prank(trader1);
        amm.buyOption(120_000e18, true, 1e18, 50_000e6);

        (uint256 wethAfter, uint256 usdcAfter, , , ) = amm.pool();

        // Pool should have more USDC (premium collected)
        assertGt(usdcAfter, usdcBefore);

        // Settle OTM (LP keeps premium)
        vm.warp(block.timestamp + EXPIRY + 1);
        amm.settleOption(1, 115_000e18); // OTM

        // LP withdraws
        uint256 shares = amm.lpShares(lp1);
        vm.prank(lp1);
        amm.withdrawLiquidity(shares);

        // LP should have profit
        assertGt(usdc.balanceOf(lp1), 1_000_000e6 - 100_000e6); // More than initial deposit
    }
}
