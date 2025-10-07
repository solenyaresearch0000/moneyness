// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/token/ERC721/ERC721.sol";
import "@openzeppelin/security/ReentrancyGuard.sol";
import "@openzeppelin/access/Ownable.sol";
import "@openzeppelin/security/Pausable.sol";
import "./interfaces/IERC20.sol";
import "./libraries/DecimalMath.sol";
import "./libraries/SignedDecimalMath.sol";
import "./libraries/SVIPricing.sol";

/**
 * @title OptionsAMM
 * @notice Automated Market Maker for ETH options with SVI-based pricing
 * @dev LPs provide ETH and USDC to write options (short straddle strategy)
 */
contract OptionsAMM is ERC721, ReentrancyGuard, Ownable, Pausable {
    using DecimalMath for uint256;
    using SignedDecimalMath for int256;

    // Constants
    IERC20 public immutable USDC;
    uint256 public constant USDC_DECIMALS = 1e6;
    uint256 public constant ETH_PRICE = 2500e18; // $2500 with 18 decimals
    uint256 public immutable EXPIRY; // Set at deployment

    // SVI Parameters (recalibrated for realistic pricing)
    SVIPricing.SVIParams public sviParams =
        SVIPricing.SVIParams({
            a: 5e15, // 0.005 - Reduced base variance 
            b: 20e15, // 0.02 - Reduced variance scale
            rho: -300e15, // -0.3 - Negative skew for crypto
            m: 0, // 0 - Centered at ATM
            sigma: 100e15 // 0.1 - Reduced smile curvature
        });

    // Pool state
    struct Pool {
        uint256 totalEth; // Total ETH in pool
        uint256 totalUsdc; // Total USDC in pool
        uint256 lockedEth; // ETH locked for calls
        uint256 lockedUsdc; // USDC locked for puts
        uint256 totalShares; // Total LP shares
        uint256 accumulatedFees; // Trading fees collected
    }

    // LP position
    struct LPPosition {
        uint256 shares;
        uint256 initialEth;
        uint256 initialUsdc;
        uint256 depositTimestamp;
    }

    // Option data
    struct Option {
        uint256 strike; // Strike price (18 decimals)
        uint256 amount; // Size in ETH terms (18 decimals)
        bool isCall;
        uint256 premium; // Premium paid (in ETH)
        uint256 collateralLocked;
    }

    // State variables
    Pool public pool;
    mapping(address => LPPosition) public lpPositions;
    mapping(uint256 => Option) public options;
    mapping(uint256 => int256) public netExposureByStrike; // Net short exposure per strike
    uint256 public nextTokenId;

    // Events
    event LiquidityAdded(
        address indexed lp,
        uint256 ethAmount,
        uint256 usdcAmount,
        uint256 shares
    );
    event LiquidityRemoved(
        address indexed lp,
        uint256 ethAmount,
        uint256 usdcAmount,
        uint256 shares
    );
    event OptionPurchased(
        address indexed buyer,
        uint256 tokenId,
        uint256 strike,
        bool isCall,
        uint256 amount,
        uint256 premium
    );
    event OptionExercised(uint256 tokenId, uint256 payout, bool inEth);
    event FeesDistributed(uint256 amount);

    constructor(address _usdc) ERC721("ETH Options AMM", "ETHOPTS") {
        USDC = IERC20(_usdc);
        EXPIRY = block.timestamp + 30 days; // 30 days from deployment
        _transferOwnership(msg.sender);
    }


    /**
     * @notice Remove liquidity from the pool
     * @param shares Number of LP shares to redeem
     */
    function removeLiquidity(uint256 shares) external nonReentrant {
        require(
            shares > 0 && shares <= lpPositions[msg.sender].shares,
            "Invalid shares"
        );

        // Calculate proportional amounts
        uint256 ethAmount = shares.multiplyDecimal(pool.totalEth).divideDecimal(
            pool.totalShares
        );
        uint256 usdcAmount = shares
            .multiplyDecimal(pool.totalUsdc)
            .divideDecimal(pool.totalShares);

        // Check available liquidity
        require(ethAmount <= pool.totalEth - pool.lockedEth, "ETH locked");
        require(usdcAmount <= pool.totalUsdc - pool.lockedUsdc, "USDC locked");

        // Update state
        pool.totalEth -= ethAmount;
        pool.totalUsdc -= usdcAmount;
        pool.totalShares -= shares;

        lpPositions[msg.sender].shares -= shares;

        // Transfer assets
        payable(msg.sender).transfer(ethAmount);
        USDC.transfer(msg.sender, usdcAmount);

        emit LiquidityRemoved(msg.sender, ethAmount, usdcAmount, shares);
    }


    /**
     * @notice Exercise option at expiry
     * @param tokenId Option NFT token ID
     */
    function exerciseOption(uint256 tokenId) external nonReentrant {
        require(block.timestamp >= EXPIRY, "Not expired");
        require(ownerOf(tokenId) == msg.sender, "Not owner");

        Option memory opt = options[tokenId];

        if (opt.isCall) {
            // Call option: receive ETH if ITM
            if (ETH_PRICE > opt.strike) {
                // Payout = (spot - strike) / spot * amount
                uint256 payout = (ETH_PRICE - opt.strike)
                    .multiplyDecimal(opt.amount)
                    .divideDecimal(ETH_PRICE);

                // Update state
                pool.lockedEth -= opt.collateralLocked;
                pool.totalEth -= payout;
                netExposureByStrike[opt.strike] -= int256(opt.amount);

                // Transfer payout
                payable(msg.sender).transfer(payout);

                emit OptionExercised(tokenId, payout, true);
            } else {
                // OTM - just unlock collateral
                pool.lockedEth -= opt.collateralLocked;
                netExposureByStrike[opt.strike] -= int256(opt.amount);
            }
        } else {
            // Put option: receive USDC if ITM
            if (opt.strike > ETH_PRICE) {
                // Payout in USDC = (strike - spot) * amount / ETH_PRICE
                uint256 payoutUsd = (opt.strike - ETH_PRICE)
                    .multiplyDecimal(opt.amount)
                    .divideDecimal(ETH_PRICE);
                uint256 payoutUsdc = payoutUsd / 1e12; // Convert to USDC decimals

                // Update state
                pool.lockedUsdc -= opt.collateralLocked;
                pool.totalUsdc -= payoutUsdc;
                netExposureByStrike[opt.strike] -= int256(opt.amount);

                // Transfer payout
                USDC.transfer(msg.sender, payoutUsdc);

                emit OptionExercised(tokenId, payoutUsdc, false);
            } else {
                // OTM - just unlock collateral
                pool.lockedUsdc -= opt.collateralLocked;
                netExposureByStrike[opt.strike] -= int256(opt.amount);
            }
        }

        // Burn NFT
        _burn(tokenId);
        delete options[tokenId];
    }

    /**
     * @notice Get current pool value in USD terms
     */
    function _getPoolValue() internal view returns (uint256) {
        uint256 ethValueUsd = pool.totalEth.multiplyDecimal(ETH_PRICE);
        uint256 usdcValue18 = pool.totalUsdc * 1e12;
        return ethValueUsd + usdcValue18;
    }

    /**
     * @notice Get available pool value (not locked)
     */
    function _getAvailableValue() internal view returns (uint256) {
        uint256 availableEth = pool.totalEth - pool.lockedEth;
        uint256 availableUsdc = pool.totalUsdc - pool.lockedUsdc;
        return availableEth.multiplyDecimal(ETH_PRICE) + (availableUsdc * 1e12);
    }

    // View functions
    function getPoolInfo()
        external
        view
        returns (
            uint256 totalEth,
            uint256 totalUsdc,
            uint256 availableEth,
            uint256 availableUsdc,
            uint256 totalValue,
            uint256 utilizationRate
        )
    {
        totalEth = pool.totalEth;
        totalUsdc = pool.totalUsdc;
        availableEth = pool.totalEth - pool.lockedEth;
        availableUsdc = pool.totalUsdc - pool.lockedUsdc;
        totalValue = _getPoolValue();

        if (totalValue > 0) {
            uint256 lockedValue = pool.lockedEth.multiplyDecimal(ETH_PRICE) +
                (pool.lockedUsdc * 1e12);
            utilizationRate = lockedValue.multiplyDecimal(100e18).divideDecimal(
                    totalValue
                );
        }
    }

    function getQuote(
        uint256 strike,
        uint256 amount,
        bool isCall
    ) external view returns (uint256 premium, uint256 spread) {
        premium = SVIPricing.calculatePremium(
            ETH_PRICE,
            strike,
            EXPIRY,
            sviParams,
            isCall,
            amount
        );

        spread = SVIPricing.calculateDynamicSpread(
            _getPoolValue(),
            _getAvailableValue(),
            netExposureByStrike[strike]
        );

        uint256 totalPremium = premium.multiplyDecimal(
            DecimalMath.UNIT + spread
        );
        return (totalPremium, spread);
    }

    // ============ ADMIN FUNCTIONS ============

    /**
     * @notice Update SVI parameters (admin only)
     * @param newParams New SVI parameters
     */
    function updateSVIParams(SVIPricing.SVIParams calldata newParams) external onlyOwner {
        sviParams = newParams;
    }

    /**
     * @notice Emergency pause (admin only)
     */
    function pause() external onlyOwner {
        _pause();
    }

    /**
     * @notice Unpause (admin only)
     */
    function unpause() external onlyOwner {
        _unpause();
    }

    /**
     * @notice Withdraw accumulated fees (admin only)
     */
    function withdrawFees() external onlyOwner {
        uint256 fees = pool.accumulatedFees;
        pool.accumulatedFees = 0;
        payable(owner()).transfer(fees);
    }

    // ============ PAUSABLE OVERRIDES ============

    /**
     * @notice Add liquidity with pause check
     */
    function addLiquidity(uint256 usdcAmount) external payable nonReentrant whenNotPaused {
        _addLiquidity(usdcAmount);
    }

    /**
     * @notice Buy option with pause check
     */
    function buyOption(
        uint256 strike,
        uint256 amount,
        bool isCall,
        uint256 maxPremium
    ) external payable nonReentrant whenNotPaused returns (uint256 tokenId) {
        return _buyOption(strike, amount, isCall, maxPremium);
    }

    // ============ INTERNAL FUNCTIONS ============

    function _addLiquidity(uint256 usdcAmount) internal {
        require(msg.value > 0 && usdcAmount > 0, "Zero amounts");

        // Convert USDC to 18 decimals for calculations
        uint256 usdcAmount18 = usdcAmount * 1e12;

        // Check ratio: msg.value * ETH_PRICE should approximately equal usdcAmount18
        uint256 ethValueInUsd = msg.value.multiplyDecimal(ETH_PRICE);
        require(
            ethValueInUsd >= usdcAmount18.multiplyDecimal(99e16) && // 99%
                ethValueInUsd <= usdcAmount18.multiplyDecimal(101e16), // 101%
            "Invalid ratio"
        );

        // Transfer USDC
        USDC.transferFrom(msg.sender, address(this), usdcAmount);

        // Calculate shares
        uint256 shares;
        if (pool.totalShares == 0) {
            // Initial deposit: shares = geometric mean of deposits
            shares = DecimalMath.sqrt(msg.value.multiplyDecimal(usdcAmount18));
        } else {
            // Subsequent deposits: proportional to total value
            uint256 totalValueBefore = _getPoolValue();
            shares = (msg.value.multiplyDecimal(ETH_PRICE) + usdcAmount18)
                .multiplyDecimal(pool.totalShares)
                .divideDecimal(totalValueBefore);
        }

        // Update state
        pool.totalEth += msg.value;
        pool.totalUsdc += usdcAmount;
        pool.totalShares += shares;

        lpPositions[msg.sender].shares += shares;
        lpPositions[msg.sender].initialEth += msg.value;
        lpPositions[msg.sender].initialUsdc += usdcAmount;
        lpPositions[msg.sender].depositTimestamp = block.timestamp;

        emit LiquidityAdded(msg.sender, msg.value, usdcAmount, shares);
    }

    function _buyOption(
        uint256 strike,
        uint256 amount,
        bool isCall,
        uint256 maxPremium
    ) internal returns (uint256 tokenId) {
        require(block.timestamp < EXPIRY, "Expired");
        require(strike > 0 && amount > 0, "Invalid params");
        require(amount >= 0.001e18, "Minimum 0.001 ETH");

        // Calculate base premium using SVI model
        uint256 basePremium = SVIPricing.calculatePremium(
            ETH_PRICE,
            strike,
            EXPIRY,
            sviParams,
            isCall,
            amount
        );

        // Calculate dynamic spread
        uint256 spread = SVIPricing.calculateDynamicSpread(
            _getPoolValue(),
            _getAvailableValue(),
            netExposureByStrike[strike]
        );

        // Total premium with spread
        uint256 totalPremium = basePremium.multiplyDecimal(
            DecimalMath.UNIT + spread
        );
        require(totalPremium <= maxPremium, "Exceeds max premium");
        require(msg.value >= totalPremium, "Insufficient payment");

        // Calculate and lock collateral
        uint256 collateralNeeded;
        if (isCall) {
            // Calls need ETH collateral
            collateralNeeded = amount;
            require(
                pool.totalEth - pool.lockedEth >= collateralNeeded,
                "Insufficient ETH"
            );
            pool.lockedEth += collateralNeeded;
        } else {
            // Puts need USDC collateral: strike * amount / ETH_PRICE
            collateralNeeded =
                strike.multiplyDecimal(amount).divideDecimal(ETH_PRICE) /
                1e12; // Convert to USDC decimals
            require(
                pool.totalUsdc - pool.lockedUsdc >= collateralNeeded,
                "Insufficient USDC"
            );
            pool.lockedUsdc += collateralNeeded;
        }

        // Update exposure tracking
        netExposureByStrike[strike] += int256(amount);

        // Add premium to pool
        pool.totalEth += totalPremium;
        pool.accumulatedFees += totalPremium / 100; // 1% fee

        // Refund excess
        if (msg.value > totalPremium) {
            payable(msg.sender).transfer(msg.value - totalPremium);
        }

        // Mint option NFT
        tokenId = nextTokenId++;
        _mint(msg.sender, tokenId);

        options[tokenId] = Option({
            strike: strike,
            amount: amount,
            isCall: isCall,
            premium: totalPremium,
            collateralLocked: collateralNeeded
        });

        emit OptionPurchased(
            msg.sender,
            tokenId,
            strike,
            isCall,
            amount,
            totalPremium
        );
    }
}
