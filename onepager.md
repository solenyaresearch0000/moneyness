

One Pager: Moneyness - Decentralized Options AMM

1. The Problem:
Decentralized crypto derivatives, especially options, lack efficient Automated Market Makers (AMMs). Existing solutions struggle with accurate pricing due to constant volatility, complex greeks calculations, and the absence of reliable volatility feeds, limiting retail and institutional adoption.

2. Our Solution: OptionsAMM
OptionsAMM is a novel, permissionless AMM protocol for buying/selling ETH call and put options against a dynamic strike volatility curve, modeled on the SVI Jump-wings parameterization. This allows granular liquidity across virtually any strike. LPs pool capital to the OptionsAMM, in exchange for earning yield from passive iron condor strategies.

3. How It Works (Key Mechanics):


    - LP Contribution: LPs deposit a crypto asset and USDC (equal value) to create "short straddle" or "iron condor" positions within the pool.

    - Option Priced by SVI: Any trader purchases puts/calls anytime, specifiable by strike and expiration. Premiums are digitally native, paid to LPs.

    - Payout & Settlement: At expiration, if an option is "in the money," it's automatically exercised, transferring a crypto asset/USDC based on the difference between strike and market price. Extra premium (beyond the initial fee) incentivizes LPs to exercise optimally. Premiums during purchase generate primary LP yield; positions also offer payout potential during exercise.


4. Why OptionsAMM? (Key Benefit):


    - For Liquidity Providers (LPs): Earn revenue/profit via premium fees collected upfront and potentially higher payouts during option exercise.

    - For Traders: Access customizable strike options, hedge portfolio volatility, speculate on directional/market moves with transparent, permissionless trading mechanics.

    - For the Market: Provides genuine On-Chain price discovery, significantly simplifies options trading compared to traditional over-the-counter markets.


5. Target Audience:


    - Yield Chasers (LPs) seeking exposure to premium markets, protocol treasury management

    - Retail Traders needing simple, affordable options access.

    - DeFi Protocols looking to integrate or utilize derivative capabilities.

    - Speculators and Hedgers passionate about crypto volatility


6. Project Vision:
To bridge the liquidity gap in the institutional crypto options space. As ETFs launch and adoption grows, creating a leading on-chain, permissionless platform for derivative trading backed by robust, scalable AMM technology.
