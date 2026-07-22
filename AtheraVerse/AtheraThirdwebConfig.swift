import Foundation

enum AtheraThirdwebConfig {
    static let clientID = "c8d62e4ec55216d4169ad674fdfc7847"
    static let domain = "athera.network"
    static let networkName = AtheraConstants.networkName
    static let chainID = AtheraConstants.chainID
    static let rpcURL = AtheraConstants.rpcURL
    static let thirdwebRPCURL = "https://\(chainID).rpc.thirdweb.com/\(clientID)"
    static let nativeTokenAddress = "0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE"
    static let nativeSymbol = AtheraConstants.nativeSymbol
    static let arxContractAddress = AtheraConstants.arxContractAddress
    static let rarxAvalancheContractAddress = "0x9D5F0bb78d14F11eE0517F4BD3fD3C13007C952c"
    static let arxDecimals = AtheraConstants.arxDecimals
    static let arxSaleWallet = AtheraConstants.arxSaleWallet
    static let marketplaceEscrowWallet = AtheraConstants.marketplaceEscrowWallet
    static let marketplacePostUploadFeeWAAX = AtheraConstants.marketplacePostUploadFeeWAAX
    static let defaultFiatCurrency = "USD"
    static let defaultOnrampCountry = "US"
    static let preferredOnrampProvider = "coinbase"
    static let appName = "AtheraVerse"
    static let defaultServerSenderWallet = "0x8bE1121Dd6b20Eba4A15C2a4b8137B2f70f0C125"
    static let rarxPublicBuyPageURL = "https://thirdweb.com/avalanche/0x9D5F0bb78d14F11eE0517F4BD3fD3C13007C952c"
    static let thirdwebRPCNote = "thirdweb managed RPC is configured, but chain 1517 currently returns Invalid chain."

    static var isConfigured: Bool {
        !clientID.isEmpty
    }
}
