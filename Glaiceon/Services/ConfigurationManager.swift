import Foundation

class ConfigurationManager {
    static let shared = ConfigurationManager()
    
    private var configuration: [String: Any] = [:]
    
    private init() {
        loadConfiguration()
    }
    
    private func loadConfiguration() {
        guard let path = Bundle.main.path(forResource: "Configuration", ofType: "plist"),
              let plist = NSDictionary(contentsOfFile: path) as? [String: Any] else {
            print("Warning: Configuration.plist not found")
            return
        }
        
        let environment = isDebugBuild ? "Development" : "Production"
        
        if let envConfig = plist[environment] as? [String: Any] {
            configuration = envConfig
        } else {
            print("Warning: \(environment) configuration not found")
        }
    }
    
    private var isDebugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }
    
    // MARK: - Public API
    
    var apiBaseURL: String {
        // 環境変数を優先し、なければplistから取得
        if let envValue = ProcessInfo.processInfo.environment["API_BASE_URL"] {
            return envValue
        }
        return configuration["APIBaseURL"] as? String ?? "https://localhost:3000"
    }
    
    var stripePublishableKey: String {
        // 環境変数を優先し、なければplistから取得
        if let envValue = ProcessInfo.processInfo.environment["STRIPE_PUBLISHABLE_KEY"] {
            return envValue
        }
        return configuration["StripePublishableKey"] as? String ?? ""
    }
    
    func getValue(for key: String) -> Any? {
        return configuration[key]
    }
    
    func getString(for key: String, defaultValue: String = "") -> String {
        return configuration[key] as? String ?? defaultValue
    }
    
    func getBool(for key: String, defaultValue: Bool = false) -> Bool {
        return configuration[key] as? Bool ?? defaultValue
    }
    
    func getInt(for key: String, defaultValue: Int = 0) -> Int {
        return configuration[key] as? Int ?? defaultValue
    }
    
    var isDebugLoggingEnabled: Bool {
        return getBool(for: "EnableDebugLogging", defaultValue: false)
    }
}