## Goal:
Create a permissionless market where any trader can efficiently buy put/call options against a pool of liquidity providers (who provide ETH for covered call, or USDC for cash secured Put) along a SVI volatility smile inspired options pricing model. This gives LPs the opportunity to earn yield on their assets by writing options, and gives the opportunity for traders to hedge/speculate on buying calls/puts.

## Smart Contract Logic:

1. Liquidity providers can gain revenue by providing liquidity to the smart contract `OptionsAMM.sol`, effectively a covered call (ETH deposits) or cash secured put (USDC deposits) strategy.
2. traders can get upside or downside protection (buy/sell calls) by spending ETH to the smart contract. This becomes revenue for the Liquidity providers who write options.
3. The SVI Parameters in line 13-19 in `OptionsAMM.sol` effectively outline the volatility smile for pricing the option. In most cases, the further the strike is from market price, the narrower the volatility smile (higher cost of premium).  Since this is a demo, the variables are pre-computed in the contract and do not require live market data feeds. The Automated Market Maker uses this pricing model to automatically match buyers of options to writers of options in an efficient way which allows for real price discovery.
4. Smart contracts can be deployed with custom expiration dates. After expiration, sells/buys are frozen and LP withdraws are the only function allowed.
 


## Hypothetical Call Example:
The liquidity provided by Alan, a liquidity provider, is used to write call and put options for traders like Leo. Alan, a liquidity provider, deposits 1 ETH in the smart contract liquidity pool to generate covered call premiums by allowing traders like Leo to buy calls. This liquidity pool expires at the end of the month and the current market price is $2500 USD per ETH. Leo, a trader, buys a single call option (1 ETH exposure) at $2700 strike by spending the option premium, 0.001 ETH (call premiums are quoted in ETH) to the same smart contract where liquidity providers deposit liquidity. The premium cost to Leo is determined by the variables set in `SVI Parameters` in line 13-19 of `OptionsAMM.sol`.  This would allow Leo to get upside protection by having the obligation to exercise the option upon expiration (european style option). In exchange, the Liquidity provider, Alan, collects Leo's premium (0.001 ETH) and is entitled to withdrawing it upon expiration. If the option expires worthless, Leo does not get anything from the contract upon expiration, but Alan gets to withdraw his liquidity plus premiums he collects from traders like Leo.  However, if the option expires in the money ($2800), Alan is forced to sell his 1 ETH at the strike price of $2700 for 2700 USDC. This means, Alan is able to withdraw only 2700 USDC and 0.001 ETH (call premium from Leo) from the smart contract liquidity pool. However, Leo gets to withdraw 0.035714286 ETH; calculated as follows `($2800 Market price - $2700 strike price) / $2800 market price)` from the smart contract liquidity pool. In this scenario the profit calculations are as follows:

Leo gains 0.034714286 ETH in profit, whereas Alan gains $200 + 0.001 ETH; however alan incurs a opportunity cost of $300.

Hypothetical put example: in the same scenario, ALan, a liquidity provider, provides 2500 USDC to the same smart contract liquidity pool (yes, this pool holds both ETH and USDC). The market price of eth is $2500 USD, and this pool expires at the end of the month. 
