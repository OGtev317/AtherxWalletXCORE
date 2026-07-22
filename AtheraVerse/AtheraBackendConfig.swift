import Foundation

enum AtheraBackendConfig {
    private static let backendBaseURLEnvKey = "ATHERA_BACKEND_BASE_URL"
    static let backendBaseURL: String = {
        let value = ProcessInfo.processInfo.environment[backendBaseURLEnvKey]?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? "http://127.0.0.1:8788" : value
    }()
    static let supabaseURL = "https://YOUR-PROJECT.supabase.co"
    static let supabaseAnonKey = "YOUR-SUPABASE-ANON-KEY"
    static let profileTable = "profiles"
    static let defaultProfileID = "0x141a593945004640fe19857c455d3e7a393a1835"
    static let thirdwebSecretKey = ""

    static var isSupabaseConfigured: Bool {
        supabaseURL.hasPrefix("https://")
            && !supabaseURL.contains("YOUR-PROJECT")
            && !supabaseAnonKey.contains("YOUR-SUPABASE")
            && URL(string: supabaseURL) != nil
    }

    static var hasBackendURL: Bool {
        URL(string: backendBaseURL) != nil
    }

    static var isThirdwebConfigured: Bool {
        !thirdwebSecretKey.isEmpty
            && !thirdwebSecretKey.contains("YOUR-THIRDWEB")
    }
}
