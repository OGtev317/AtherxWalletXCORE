import Foundation

enum AtheraConstants {
    static let networkName = "Athera"
    static let chainID = 1517
    static let nativeSymbol = "WAAX"
    static let nativeName = "Wrapped Athera"
    static let localRPCURL = "http://127.0.0.1:9650/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc"
    static let rpcURL = "https://rpc.athera.network/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc"
    static let blockchainID = "LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N"
    static let subnetID = "2uoDdh9FZi4HFDKQMYAztVXSYEwYkknvo9EZJfnQbYrVw8k75n"

    static let arxName = "AtheraX"
    static let arxSymbol = "ARX"
    static let arxContractAddress = "0xb1435740f3dF05E09E696013CD7e4510e2462b92"
    static let arxDecimals = 18
    static let rarxName = "Reward ARX"
    static let rarxSymbol = "rARX"
    static let rarxContractAddress = "0x9D5F0bb78d14F11eE0517F4BD3fD3C13007C952c"
    static let avaxName = "Avalanche"
    static let avaxSymbol = "AVAX"
    static let avalancheChainID = 43114
    static let avalancheRPCURL = "https://api.avax.network/ext/bc/C/rpc"
    static let arxTotalSupply = "500,000,000"
    static let ownerWallet = "0x141a593945004640Fe19857C455d3E7A393a1835"
    static let ownerWalletDisplay = "0x141a...1835"

    static let arxSaleWallet = ownerWallet
    static let marketplaceEscrowWallet = ownerWallet
    static let arxPerWAAX = 100
    static let marketplacePostUploadFeeWAAX = "0.01"

    // Athera Passport Registry
    static let passportRegistryContractAddress = "0xA33c065d38c7AEb5d2f046E883888Cd441809c9D"
    static let deprecatedPassportRegistryContractAddress = "0x84B325D8612a570089821E165Bc429720e3C4781"
    static let passportOwnerWallet = "0x7a595334e59f7E5D703550210cb55c1d4448C57F"
    static let passportTreasuryWallet = passportOwnerWallet
    static let passportPaymentMode = "AuthorizedIssuer"
    static let passportCreationFeeRARX = "143"
    static let passportVerificationTierFeeRARX = "215"
    static let passportAvatarUpdateFeeRARX = "143"
    static let passportRequiredFeeRARX = "358"

    // Freelancer MVP
    // Replace with deployed escrow contract on Athera before production usage.
    static let freelanceEscrowContractAddress = "0xC080A08963f7A515989303C6b7537aC83A4CaEB0"
    static let freelanceDefaultGracePeriodSeconds: UInt64 = 86_400
    static let freelancerSpendSplitPercent = 70
    static let freelancerTaxSplitPercent = 20
    static let freelancerReserveSplitPercent = 10

    // AtheraVerse Orbit L3 — public testnet read configuration only.
    // This is intentionally separate from Athera L1. ETH is the L3 gas token;
    // ATC is a non-redeemable test credit and is not ARX, rARX, or WAAX.
    static let atheraVerseL3Name = "AtheraVerse L3 Testnet"
    static let atheraVerseL3ChainID = 151_700_001
    static let atheraVerseL3RPCURL = "https://l3-rpc.atheraverse.net"
    static let atheraVerseL3GasSymbol = "ETH"
    static let atheraVerseL3WETHAddress = "0xEf82E6F34E8F79e9EfCE76ed3FDaB1a0716D227A"
    static let atheraVerseL3TestCreditAddress = "0x9ff2a5c9306f508e6842cba482c5f2af106235c6"
    static let atheraVerseL3PoolAddress = "0xDA0A20A037038518B5fDC435Be7e20Db9972f1cf"
    static let atheraVerseL3RouterAddress = "0x88341ea2d9de30d0ae2143fba573f11c18b93fdc"
}
