// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/token/ERC20/IERC20.sol";
import "@openzeppelin/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/security/ReentrancyGuard.sol";
import "@openzeppelin/access/Ownable.sol";
import "./libraries/DecimalMath.sol";
import "./libraries/SimplifiedBS.sol";
import "./libraries/VolatilityOracle.sol";

/**
 * @title MoneynessAMM
 * @notice Bitcoin Options AMM - LPs write options, traders buy them
 * @dev  FULLY FUNCTIONAL without oracles (uses pre-computed values)
 *       - Fixed-point math (18 decimals) for all calculations
 *       - Pre-computed volatility lookup table
 *       - Simplified Black-Scholes (no expensive ln/exp)
 *       - Dynamic fee multiplier (Solution 3)
 */
contract MoneynessAMM is ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;
    using DecimalMath for uint256;

    //////////////
    // Constants
    //////////////

    uint256 public constant PRECISION = 1e18;
    uint256 public constant MAX_UTILIZATION = 98e16; // 98%
    uint256 public immutable EXPIRY; // Option expiry timestamp

    //////////////
    // Assets
    //////////////

    IERC20 public immutable weth; // Collateral for covered calls
    IERC20 public immutable usdc; // Collateral for cash-secured puts

    //////////////
    // Pool State
    //////////////

    struct Pool {
        uint256 totalWeth; // Total WETH deposited by LPs
        uint256 totalUsdc; // Total USDC deposited by LPs
        uint256 lockedWeth; // WETH locked in call options
        uint256 lockedUsdc; // USDC locked in put options
        uint256 totalShares; // LP shares for proportional withdrawals
    }

    Pool public pool;

    //////////////
    // LP Positions
    //////////////

    mapping(address => uint256) public lpShares;

    //////////////
    // Option Positions
    //////////////

    struct OptionPosition {
        address buyer;
        uint256 strike; // 18 decimals
        uint256 amount; // BTC notional (18 decimals)
        bool isCall;
        uint256 premiumPaid; // Premium in USDC (6 decimals)
        bool settled;
    }

    mapping(uint256 => OptionPosition) public options;
    uint256 public nextOptionId = 1;

    //////////////
    // Events
    //////////////

    event LPDeposit(address indexed lp, uint256 wethAmount, uint256 usdcAmount, uint256 shares);
    event LPWithdraw(address indexed lp, uint256 wethAmount, uint256 usdcAmount, uint256 shares);
    event OptionBought(
        uint256 indexed optionId,
        address indexed buyer,
        uint256 strike,
        bool isCall,
        uint256 amount,
        uint256 premium
    );
    event OptionSettled(uint256 indexed optionId, uint256 payout, address buyer);

    //////////////
    // Constructor
    //////////////

    constructor(
        address _weth,
        address _usdc,
        uint256 _expiryTimestamp
    ) {
        weth = IERC20(_weth);
        usdc = IERC20(_usdc);
        EXPIRY = _expiryTimestamp;
    }

    //////////////
    // LP FUNCTIONS (Provide liquidity to write options)
    //////////////

    /**
     * @notice Deposit WETH and USDC to become an LP
     * @param wethAmount WETH to deposit (18 decimals)
     * @param usdcAmount USDC to deposit (6 decimals)
     */
    function depositLiquidity(
        uint256 wethAmount,
        uint256 usdcAmount
    ) external nonReentrant {
        require(wethAmount > 0 || usdcAmount > 0, "Zero deposit");

        // Calculate LP shares (proportional to TVL)
        uint256 shares;
        if (pool.totalShares == 0) {
            // First deposit: shares = total value in WETH terms
            uint256 usdcInWeth = (usdcAmount * PRECISION) / 1e6 / 120_000; // Assume $120k BTC
            shares = wethAmount + usdcInWeth;
        } else {
            // Subsequent: shares proportional to existing pool
            uint256 wethValue = wethAmount;
            uint256 usdcValue = (usdcAmount * PRECISION) / 1e6 / 120_000;
            uint256 totalValue = wethValue + usdcValue;
            shares = totalValue.multiplyDecimal(pool.totalShares).divideDecimal(
                pool.totalWeth + (pool.totalUsdc * PRECISION) / 1e6 / 120_000
            );
        }

        // Transfer tokens
        if (wethAmount > 0) {
            weth.safeTransferFrom(msg.sender, address(this), wethAmount);
            pool.totalWeth += wethAmount;
        }
        if (usdcAmount > 0) {
            usdc.safeTransferFrom(msg.sender, address(this), usdcAmount);
            pool.totalUsdc += usdcAmount;
        }

        // Mint LP shares
        lpShares[msg.sender] += shares;
        pool.totalShares += shares;

        emit LPDeposit(msg.sender, wethAmount, usdcAmount, shares);
    }

    /**
     * @notice Withdraw WETH and USDC (only unlocked portion)
     * @param sharesToBurn LP shares to redeem
     */
    function withdrawLiquidity(uint256 sharesToBurn) external nonReentrant {
        require(sharesToBurn > 0, "Zero withdrawal");
        require(lpShares[msg.sender] >= sharesToBurn, "Insufficient shares");

        // Calculate proportional assets
        uint256 wethAmount = sharesToBurn.multiplyDecimal(pool.totalWeth).divideDecimal(pool.totalShares);
        uint256 usdcAmount = sharesToBurn.multiplyDecimal(pool.totalUsdc).divideDecimal(pool.totalShares);

        // Check utilization (cannot withdraw locked collateral)
        uint256 availableWeth = pool.totalWeth - pool.lockedWeth;
        uint256 availableUsdc = pool.totalUsdc - pool.lockedUsdc;

        require(wethAmount <= availableWeth, "WETH over-utilized");
        require(usdcAmount <= availableUsdc, "USDC over-utilized");

        // Burn shares
        lpShares[msg.sender] -= sharesToBurn;
        pool.totalShares -= sharesToBurn;
        pool.totalWeth -= wethAmount;
        pool.totalUsdc -= usdcAmount;

        // Transfer tokens
        if (wethAmount > 0) {
            weth.safeTransfer(msg.sender, wethAmount);
        }
        if (usdcAmount > 0) {
            usdc.safeTransfer(msg.sender, usdcAmount);
        }

        emit LPWithdraw(msg.sender, wethAmount, usdcAmount, sharesToBurn);
    }

    //////////////
    // TRADER FUNCTIONS (Buy options from pool)
    //////////////

    /**
     * @notice Buy option from AMM
     * @param strike Strike price in USD (18 decimals)
     * @param isCall True for call, false for put
     * @param amount BTC notional (18 decimals, e.g. 1.5e18 = 1.5 BTC)
     * @param maxPremium Maximum premium in USDC willing to pay (slippage protection)
     * @return optionId Unique option ID
     */
    function buyOption(
        uint256 strike,
        bool isCall,
        uint256 amount,
        uint256 maxPremium
    ) external nonReentrant returns (uint256 optionId) {
        require(block.timestamp < EXPIRY, "Expired");
        require(amount > 0, "Zero amount");

        // Get spot price (hardcoded for PoC, use oracle in production)
        uint256 spot = VolatilityOracle.getBTCSpotPrice(); // $120,000

        // Check capacity
        if (isCall) {
            // Covered calls: need WETH collateral (1 WETH per 1 BTC notional)
            uint256 requiredWeth = amount;
            require(
                pool.lockedWeth + requiredWeth <= pool.totalWeth.multiplyDecimal(MAX_UTILIZATION),
                "Insufficient WETH capacity"
            );
            pool.lockedWeth += requiredWeth;
        } else {
            // Cash-secured puts: need USDC collateral (strike * amount)
            uint256 requiredUsdc = strike.multiplyDecimal(amount) / PRECISION * 1e6; // Convert to 6 decimals
            require(
                pool.lockedUsdc + requiredUsdc <= pool.totalUsdc.multiplyDecimal(MAX_UTILIZATION),
                "Insufficient USDC capacity"
            );
            pool.lockedUsdc += requiredUsdc;
        }

        // Calculate premium
        uint256 premiumPerBTC = _calculatePremium(spot, strike, isCall);
        uint256 totalPremiumWeth = premiumPerBTC.multiplyDecimal(amount);

        // Convert to USDC (6 decimals)
        uint256 totalPremiumUsdc = (totalPremiumWeth * 120_000) / PRECISION * 1e6;

        require(totalPremiumUsdc <= maxPremium, "Slippage exceeded");

        // Collect premium from buyer
        usdc.safeTransferFrom(msg.sender, address(this), totalPremiumUsdc);
        pool.totalUsdc += totalPremiumUsdc; // Premium goes to LPs

        // Mint option NFT
        optionId = nextOptionId++;
        options[optionId] = OptionPosition({
            buyer: msg.sender,
            strike: strike,
            amount: amount,
            isCall: isCall,
            premiumPaid: totalPremiumUsdc,
            settled: false
        });

        emit OptionBought(optionId, msg.sender, strike, isCall, amount, totalPremiumUsdc);
    }

    /**
     * @notice Calculate option premium (internal)
     * @param spot Current BTC price (18 decimals)
     * @param strike Strike price (18 decimals)
     * @param isCall True for call, false for put
     * @return premium Premium per 1 BTC in WETH terms (18 decimals)
     */
    function _calculatePremium(
        uint256 spot,
        uint256 strike,
        bool isCall
    ) internal view returns (uint256 premium) {
        uint256 timeToExpiry = EXPIRY - block.timestamp;

        // Get moneyness for volatility lookup
        uint256 moneyness = strike.divideDecimal(spot);

        // Get implied vol from pre-computed table
        uint256 volatility = VolatilityOracle.getImpliedVolatility(moneyness, timeToExpiry);

        // Calculate base premium using simplified BS
        premium = SimplifiedBS.calculatePremium(spot, strike, timeToExpiry, volatility, isCall);

        // Apply dynamic fee multiplier (Solution 3)
        uint256 utilization = isCall
            ? pool.lockedWeth.divideDecimal(pool.totalWeth)
            : pool.lockedUsdc.divideDecimal(pool.totalUsdc);
        uint256 feeMultiplier = VolatilityOracle.getDynamicFeeMultiplier(utilization);

        premium = premium.multiplyDecimal(feeMultiplier);
    }

    //////////////
    // SETTLEMENT (After expiry)
    //////////////

    /**
     * @notice Settle option at expiry
     * @param optionId Option ID to settle
     * @param settlementPrice Final BTC price (18 decimals)
     */
    function settleOption(uint256 optionId, uint256 settlementPrice) external nonReentrant {
        require(block.timestamp >= EXPIRY, "Not expired yet");

        OptionPosition storage opt = options[optionId];
        require(!opt.settled, "Already settled");
        require(opt.buyer != address(0), "Invalid option");

        // Calculate payout
        uint256 intrinsic = SimplifiedBS.intrinsicValue(settlementPrice, opt.strike, opt.isCall);
        uint256 payoutPerBTC = intrinsic;
        uint256 totalPayout = payoutPerBTC.multiplyDecimal(opt.amount);

        // Transfer payout to buyer
        if (totalPayout > 0) {
            if (opt.isCall) {
                // Pay in WETH
                weth.safeTransfer(opt.buyer, totalPayout);
                pool.lockedWeth -= opt.amount;
                pool.totalWeth -= totalPayout; // LP loss
            } else {
                // Pay in USDC (convert from WETH terms)
                uint256 payoutUsdc = (totalPayout * 120_000) / PRECISION * 1e6;
                usdc.safeTransfer(opt.buyer, payoutUsdc);
                pool.lockedUsdc -= opt.strike.multiplyDecimal(opt.amount) / PRECISION * 1e6;
                pool.totalUsdc -= payoutUsdc; // LP loss
            }
        } else {
            // OTM: unlock collateral, LPs keep premium
            if (opt.isCall) {
                pool.lockedWeth -= opt.amount;
            } else {
                pool.lockedUsdc -= opt.strike.multiplyDecimal(opt.amount) / PRECISION * 1e6;
            }
        }

        opt.settled = true;
        emit OptionSettled(optionId, totalPayout, opt.buyer);
    }

    //////////////
    // View Functions
    //////////////

    function getPoolUtilization() external view returns (uint256 wethUtil, uint256 usdcUtil) {
        wethUtil = pool.totalWeth > 0 ? pool.lockedWeth.divideDecimal(pool.totalWeth) : 0;
        usdcUtil = pool.totalUsdc > 0 ? pool.lockedUsdc.divideDecimal(pool.totalUsdc) : 0;
    }

    function quotePremium(
        uint256 strike,
        bool isCall,
        uint256 amount
    ) external view returns (uint256 premiumUsdc) {
        uint256 spot = VolatilityOracle.getBTCSpotPrice();
        uint256 premiumWeth = _calculatePremium(spot, strike, isCall).multiplyDecimal(amount);
        premiumUsdc = (premiumWeth * 120_000) / PRECISION * 1e6;
    }
}
