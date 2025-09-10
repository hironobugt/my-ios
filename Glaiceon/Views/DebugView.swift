import SwiftUI
import os.log

struct DebugView: View {
    @State private var logs: [LogEntry] = []
    @State private var isAutoRefresh = true
    @State private var showingNetworkTest = false
    
    var body: some View {
        NavigationView {
            VStack {
                // Controls
                HStack {
                    Button("Clear Logs") {
                        logs.removeAll()
                    }
                    .buttonStyle(.bordered)
                    
                    Spacer()
                    
                    Toggle("Auto Refresh", isOn: $isAutoRefresh)
                        .toggleStyle(.switch)
                    
                    Button("Network Test") {
                        showingNetworkTest = true
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding()
                
                // Configuration Info
                VStack(alignment: .leading, spacing: 8) {
                    Text("Configuration")
                        .font(.headline)
                    
                    HStack {
                        Text("API Base URL:")
                        Spacer()
                        Text(ConfigurationManager.shared.apiBaseURL)
                            .foregroundColor(.secondary)
                            .font(.caption)
                    }
                    
                    HStack {
                        Text("Stripe Key:")
                        Spacer()
                        Text(ConfigurationManager.shared.stripePublishableKey.isEmpty ? "Not Set" : "Set")
                            .foregroundColor(ConfigurationManager.shared.stripePublishableKey.isEmpty ? .red : .green)
                            .font(.caption)
                    }
                    
                    HStack {
                        Text("Auth Token:")
                        Spacer()
                        Text(AuthService.shared.isAuthenticated ? "Present" : "Missing")
                            .foregroundColor(AuthService.shared.isAuthenticated ? .green : .red)
                            .font(.caption)
                    }
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(8)
                .padding(.horizontal)
                
                // Logs List
                List(logs) { log in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(log.timestamp, style: .time)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            
                            Spacer()
                            
                            Text(log.level.rawValue)
                                .font(.caption)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(log.level.color)
                                .foregroundColor(.white)
                                .cornerRadius(4)
                        }
                        
                        Text(log.message)
                            .font(.system(.caption, design: .monospaced))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 2)
                }
            }
            .navigationTitle("Debug Console")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                loadLogs()
                if isAutoRefresh {
                    startAutoRefresh()
                }
            }
            .sheet(isPresented: $showingNetworkTest) {
                NetworkTestView()
            }
        }
    }
    
    private func loadLogs() {
        // In a real implementation, you would fetch logs from OSLog
        // For now, we'll add some sample logs
        logs = LogService.shared.getLogs()
    }
    
    private func startAutoRefresh() {
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            if isAutoRefresh {
                loadLogs()
            }
        }
    }
}

struct NetworkTestView: View {
    @State private var testResults: [String] = []
    @State private var isRunning = false
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            VStack {
                if isRunning {
                    ProgressView("Running network tests...")
                        .padding()
                }
                
                List(testResults, id: \.self) { result in
                    Text(result)
                        .font(.system(.caption, design: .monospaced))
                }
                
                Spacer()
                
                Button("Run Network Tests") {
                    runNetworkTests()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isRunning)
                .padding()
            }
            .navigationTitle("Network Test")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
    
    private func runNetworkTests() {
        isRunning = true
        testResults.removeAll()
        
        Task {
            await performNetworkTests()
            await MainActor.run {
                isRunning = false
            }
        }
    }
    
    private func performNetworkTests() async {
        let baseURL = ConfigurationManager.shared.apiBaseURL
        
        await addResult("🔍 Testing connectivity to: \(baseURL)")
        
        // Test 1: Basic connectivity
        await testBasicConnectivity(baseURL: baseURL)
        
        // Test 2: API endpoint availability
        await testAPIEndpoint(baseURL: baseURL)
        
        // Test 3: Authentication test
        await testAuthentication()
    }
    
    private func testBasicConnectivity(baseURL: String) async {
        guard let url = URL(string: baseURL) else {
            await addResult("❌ Invalid URL: \(baseURL)")
            return
        }
        
        do {
            let (_, response) = try await URLSession.shared.data(from: url)
            if let httpResponse = response as? HTTPURLResponse {
                await addResult("✅ Basic connectivity: HTTP \(httpResponse.statusCode)")
            }
        } catch {
            await addResult("❌ Basic connectivity failed: \(error.localizedDescription)")
        }
    }
    
    private func testAPIEndpoint(baseURL: String) async {
        let testEndpoint = baseURL + "/auth"  // 正しいエンドポイントを使用
        guard let url = URL(string: testEndpoint) else {
            await addResult("❌ Invalid API endpoint URL")
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Add a minimal test payload
        let testPayload = ["action": "test"]
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: testPayload)
            
            let (data, response) = try await URLSession.shared.data(for: request)
            if let httpResponse = response as? HTTPURLResponse {
                await addResult("📡 API endpoint test: HTTP \(httpResponse.statusCode)")
                
                if httpResponse.statusCode == 403 {
                    await addResult("🚫 403 Forbidden - Check API keys and CORS settings")
                    if let responseString = String(data: data, encoding: .utf8) {
                        await addResult("Response: \(responseString)")
                    }
                }
            }
        } catch {
            await addResult("❌ API endpoint test failed: \(error.localizedDescription)")
        }
    }
    
    private func testAuthentication() async {
        // Test unauthenticated endpoint (auth)
        await addResult("🔓 Testing unauthenticated endpoint...")
        do {
            let testPayload = ["action": "login", "username": "test", "password": "test"]
            let encoder = JSONEncoder()
            let data = try encoder.encode(testPayload)
            
            let url = URL(string: ConfigurationManager.shared.apiBaseURL + "/auth")!
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = data
            
            let (_, response) = try await URLSession.shared.data(for: request)
            if let httpResponse = response as? HTTPURLResponse {
                await addResult("✅ Unauthenticated endpoint: HTTP \(httpResponse.statusCode)")
            }
        } catch {
            await addResult("❌ Unauthenticated endpoint test failed: \(error.localizedDescription)")
        }
        
        if AuthService.shared.isAuthenticated {
            await addResult("🔐 Auth token present - testing authenticated endpoint")
            
            // Test with authenticated request
            do {
                let _: ArchiveListResponse = try await APIService.shared.request(
                    endpoint: "/archive/list",
                    method: .GET,
                    requiresAuth: true
                )
                await addResult("✅ Authenticated request successful")
            } catch {
                await addResult("❌ Authenticated request failed: \(error.localizedDescription)")
            }
        } else {
            await addResult("🔓 No auth token - user not logged in")
        }
    }
    
    @MainActor
    private func addResult(_ result: String) {
        testResults.append(result)
    }
}

// MARK: - Log Service
class LogService: ObservableObject {
    static let shared = LogService()
    
    @Published var logs: [LogEntry] = []
    private let maxLogs = 1000
    
    private init() {}
    
    func addLog(_ message: String, level: LogLevel = .info) {
        let entry = LogEntry(
            message: message,
            level: level,
            timestamp: Date()
        )
        
        DispatchQueue.main.async {
            self.logs.append(entry)
            
            // Keep only the most recent logs
            if self.logs.count > self.maxLogs {
                self.logs.removeFirst(self.logs.count - self.maxLogs)
            }
        }
    }
    
    func getLogs() -> [LogEntry] {
        return logs
    }
    
    func clearLogs() {
        logs.removeAll()
    }
}

// MARK: - Log Models
struct LogEntry: Identifiable {
    let id = UUID()
    let message: String
    let level: LogLevel
    let timestamp: Date
}

enum LogLevel: String, CaseIterable {
    case debug = "DEBUG"
    case info = "INFO"
    case warning = "WARN"
    case error = "ERROR"
    
    var color: Color {
        switch self {
        case .debug: return .gray
        case .info: return .blue
        case .warning: return .orange
        case .error: return .red
        }
    }
}

#Preview {
    DebugView()
}