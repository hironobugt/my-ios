import Foundation
import os.log

// MARK: - HTTP Methods
enum HTTPMethod: String {
    case GET = "GET"
    case POST = "POST"
    case PUT = "PUT"
    case DELETE = "DELETE"
    case PATCH = "PATCH"
}

// MARK: - API Configuration
struct APIConfig {
    static var baseURL: String {
        return ConfigurationManager.shared.apiBaseURL
    }
    
    // Authentication endpoints
    static let authEndpoint = "/auth"
    static let registerEndpoint = "/auth/register"
    
    // Archive endpoints
    static let archiveListEndpoint = "/archive/list"
    static let archiveDeleteEndpoint = "/archive"
    static let archiveThumbnailEndpoint = "/archive"
    
    // Billing endpoints
    static let billingEndpoint = "/billing"
    static let usageEndpoint = "/usage"
    
    // 開発環境用の設定
    static var isDevelopment: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }
}

// MARK: - Network Errors
enum NetworkError: Error, LocalizedError {
    case invalidURL
    case noData
    case decodingError
    case serverError(String)
    case unauthorized
    case networkFailure
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid URL"
        case .noData:
            return "No data received"
        case .decodingError:
            return "Failed to decode response"
        case .serverError(let message):
            return message
        case .unauthorized:
            return "Unauthorized access"
        case .networkFailure:
            return "Network connection failed"
        }
    }
}

// MARK: - API Service
@MainActor
class APIService: ObservableObject {
    static let shared = APIService()
    
    private let session = URLSession.shared
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()
    private let logger = Logger(subsystem: "com.example.Glaiceon", category: "APIService")
    
    private init() {
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        encoder.keyEncodingStrategy = .convertToSnakeCase
        
        // Enable detailed logging in debug mode
        #if DEBUG
        logger.info("APIService initialized with base URL: \(APIConfig.baseURL)")
        #endif
    }
    
    // MARK: - Public Generic Request Method
    func request<T: Codable, R: Codable>(
        endpoint: String,
        method: HTTPMethod = .POST,
        body: T? = nil,
        requiresAuth: Bool = true
    ) async throws -> R {
        return try await makeRequest(
            endpoint: endpoint,
            method: method.rawValue,
            body: body,
            responseType: R.self,
            requiresAuth: requiresAuth
        )
    }
    
    // MARK: - Public Request Method without body
    func request<R: Codable>(
        endpoint: String,
        method: HTTPMethod = .GET,
        requiresAuth: Bool = true
    ) async throws -> R {
        return try await makeRequest(
            endpoint: endpoint,
            method: method.rawValue,
            body: Optional<String>.none,
            responseType: R.self,
            requiresAuth: requiresAuth
        )
    }
    
    // MARK: - Generic Request Method
    private func makeRequest<T: Codable, R: Codable>(
        endpoint: String,
        method: String = "POST",
        body: T? = nil,
        responseType: R.Type,
        requiresAuth: Bool = true
    ) async throws -> R {
        guard let url = URL(string: APIConfig.baseURL + endpoint) else {
            logger.error("Invalid URL: \(APIConfig.baseURL + endpoint)")
            throw NetworkError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Add authorization header if available and required
        let hasToken = await AuthService.shared.getStoredToken() != nil
        if requiresAuth, let token = await AuthService.shared.getStoredToken() {
            let authHeader = "Bearer \(token)"
            request.setValue(authHeader, forHTTPHeaderField: "Authorization")
            logger.info("🔐 Authorization header: \(authHeader.prefix(20))...")
        }
        
        // Log request details
        logger.info("🌐 Making \(method) request to: \(url.absoluteString)")
        logger.info("📋 Headers: \(request.allHTTPHeaderFields ?? [:])")
        logger.info("🔐 Requires Auth: \(requiresAuth), Has Token: \(hasToken)")
        
        // Debug token format
        if requiresAuth, let token = await AuthService.shared.getStoredToken() {
            logger.info("🔍 Token format check - Length: \(token.count), Starts with: \(token.prefix(10))")
        }
        
        // Also log to our custom log service
        LogService.shared.addLog("🌐 \(method) \(url.absoluteString)", level: .info)
        LogService.shared.addLog("🔐 Requires Auth: \(requiresAuth), Token: \(hasToken ? "Present" : "Missing")", level: .info)
        
        if let body = body {
            do {
                let bodyData = try encoder.encode(body)
                request.httpBody = bodyData
                
                // Log request body (be careful with sensitive data)
                if let bodyString = String(data: bodyData, encoding: .utf8) {
                    // Mask sensitive fields
                    let maskedBody = maskSensitiveData(bodyString)
                    logger.info("📤 Request Body: \(maskedBody)")
                }
            } catch {
                logger.error("❌ Failed to encode request body: \(error.localizedDescription)")
                throw NetworkError.decodingError
            }
        }
        
        do {
            let (data, response) = try await session.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                logger.error("❌ Invalid HTTP response")
                throw NetworkError.networkFailure
            }
            
            // Log response details
            logger.info("📥 Response Status: \(httpResponse.statusCode)")
            logger.info("📋 Response Headers: \(httpResponse.allHeaderFields)")
            
            if let responseString = String(data: data, encoding: .utf8) {
                logger.info("📄 Response Body: \(responseString)")
            }
            
            if httpResponse.statusCode == 401 {
                logger.error("🚫 Unauthorized (401) - Token may be invalid or expired")
                throw NetworkError.unauthorized
            }
            
            if httpResponse.statusCode == 403 {
                logger.error("🚫 Forbidden (403) - Access denied. Check API keys and permissions")
                LogService.shared.addLog("🚫 403 Forbidden - Access denied", level: .error)
                
                if let responseString = String(data: data, encoding: .utf8) {
                    logger.error("403 Response: \(responseString)")
                    LogService.shared.addLog("403 Response: \(responseString)", level: .error)
                }
                throw NetworkError.serverError("Access forbidden (403). Check API configuration and permissions.")
            }
            
            if httpResponse.statusCode >= 400 {
                // Try to decode error response
                if let errorResponse = try? decoder.decode(ErrorResponse.self, from: data) {
                    logger.error("❌ Server Error: \(errorResponse.error)")
                    throw NetworkError.serverError(errorResponse.error)
                } else {
                    let errorMessage = "Server error with status code: \(httpResponse.statusCode)"
                    logger.error("❌ \(errorMessage)")
                    throw NetworkError.serverError(errorMessage)
                }
            }
            
            do {
                let result = try decoder.decode(responseType, from: data)
                logger.info("✅ Successfully decoded response")
                return result
            } catch {
                logger.error("❌ Decoding error: \(error.localizedDescription)")
                if let responseString = String(data: data, encoding: .utf8) {
                    logger.error("Raw response: \(responseString)")
                }
                
                // より詳細なデコードエラー情報
                if let decodingError = error as? DecodingError {
                    switch decodingError {
                    case .keyNotFound(let key, let context):
                        logger.error("Key '\(key.stringValue)' not found: \(context.debugDescription)")
                    case .typeMismatch(let type, let context):
                        logger.error("Type mismatch for type \(type): \(context.debugDescription)")
                    case .valueNotFound(let type, let context):
                        logger.error("Value not found for type \(type): \(context.debugDescription)")
                    case .dataCorrupted(let context):
                        logger.error("Data corrupted: \(context.debugDescription)")
                    @unknown default:
                        logger.error("Unknown decoding error: \(error)")
                    }
                }
                
                throw NetworkError.decodingError
            }
            
        } catch {
            if error is NetworkError {
                throw error
            } else {
                logger.error("❌ Network failure: \(error.localizedDescription)")
                throw NetworkError.networkFailure
            }
        }
    }
    
    // MARK: - Helper Methods
    private func maskSensitiveData(_ jsonString: String) -> String {
        var masked = jsonString
        
        // Mask common sensitive fields
        let sensitiveFields = ["password", "token", "confirmationCode", "newPassword", "fileContent"]
        
        for field in sensitiveFields {
            let pattern = "\"" + field + "\"\\s*:\\s*\"[^\"]*\""
            let replacement = field == "fileContent" ? "\"" + field + "\":\"[BASE64_DATA_\(jsonString.count)_CHARS]\"" : "\"" + field + "\":\"***\""
            masked = masked.replacingOccurrences(
                of: pattern,
                with: replacement,
                options: .regularExpression
            )
        }
        
        return masked
    }
    
    // MARK: - Authentication API Methods
    func signIn(username: String, password: String) async throws -> AuthResponse {
        let request = SignInRequest(username: username, password: password)
        return try await makeRequest(
            endpoint: APIConfig.authEndpoint,  // /auth エンドポイントを使用
            body: request,
            responseType: AuthResponse.self,
            requiresAuth: false  // ログインは認証不要
        )
    }
    
    func signUp(
        username: String,
        password: String,
        email: String,
        givenName: String? = nil,
        familyName: String? = nil
    ) async throws -> AuthResponse {
        let request = SignUpRequest(
            username: username,
            password: password,
            email: email,
            givenName: givenName,
            familyName: familyName
        )
        return try await makeRequest(
            endpoint: APIConfig.registerEndpoint,
            body: request,
            responseType: AuthResponse.self,
            requiresAuth: false  // 登録は認証不要
        )
    }
    
    func confirmSignUp(username: String, confirmationCode: String) async throws -> AuthResponse {
        let request = ConfirmSignUpRequest(username: username, confirmationCode: confirmationCode)
        return try await makeRequest(
            endpoint: APIConfig.registerEndpoint,
            body: request,
            responseType: AuthResponse.self,
            requiresAuth: false  // 確認は認証不要
        )
    }
    
    func resendConfirmation(username: String) async throws -> AuthResponse {
        let request = ResendConfirmationRequest(username: username)
        return try await makeRequest(
            endpoint: APIConfig.registerEndpoint,
            body: request,
            responseType: AuthResponse.self,
            requiresAuth: false  // 再送信は認証不要
        )
    }
    
    func forgotPassword(username: String) async throws -> AuthResponse {
        let request = ForgotPasswordRequest(username: username)
        return try await makeRequest(
            endpoint: APIConfig.registerEndpoint,
            body: request,
            responseType: AuthResponse.self,
            requiresAuth: false  // パスワード忘れは認証不要
        )
    }
    
    func resetPassword(
        username: String,
        confirmationCode: String,
        newPassword: String
    ) async throws -> AuthResponse {
        let request = ResetPasswordRequest(
            username: username,
            confirmationCode: confirmationCode,
            newPassword: newPassword
        )
        return try await makeRequest(
            endpoint: APIConfig.registerEndpoint,
            body: request,
            responseType: AuthResponse.self,
            requiresAuth: false  // パスワードリセットは認証不要
        )
    }
    
    // MARK: - Archive API Methods
    func getArchives(
        limit: Int = 20,
        lastEvaluatedKey: String? = nil,
        sortBy: String = "uploadTimestamp",
        sortOrder: String = "desc"
    ) async throws -> ArchiveListResponse {
        var components = URLComponents(string: APIConfig.baseURL + APIConfig.archiveListEndpoint)!
        components.queryItems = [
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "sortBy", value: sortBy),
            URLQueryItem(name: "sortOrder", value: sortOrder)
        ]
        
        if let lastEvaluatedKey = lastEvaluatedKey {
            components.queryItems?.append(URLQueryItem(name: "lastEvaluatedKey", value: lastEvaluatedKey))
        }
        
        guard let url = components.url else {
            throw NetworkError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Add authorization header
        if let token = await AuthService.shared.getStoredToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        do {
            let (data, response) = try await session.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.networkFailure
            }
            
            if httpResponse.statusCode == 401 {
                throw NetworkError.unauthorized
            }
            
            if httpResponse.statusCode >= 400 {
                if let errorResponse = try? decoder.decode(ErrorResponse.self, from: data) {
                    throw NetworkError.serverError(errorResponse.error)
                } else {
                    throw NetworkError.serverError("Server error with status code: \(httpResponse.statusCode)")
                }
            }
            
            return try decoder.decode(ArchiveListResponse.self, from: data)
            
        } catch {
            if error is NetworkError {
                throw error
            } else {
                throw NetworkError.networkFailure
            }
        }
    }
    
    func deleteArchive(archiveId: String) async throws {
        struct DeleteRequest: Codable {
            let action: String
            let archiveId: String
            
            init(archiveId: String) {
                self.action = "delete"
                self.archiveId = archiveId
            }
        }
        
        struct EmptyResponse: Codable {}
        
        // DELETE /archive/{archiveId} エンドポイントを使用
        guard let url = URL(string: APIConfig.baseURL + APIConfig.archiveDeleteEndpoint + "/\(archiveId)") else {
            throw NetworkError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Add authorization header
        if let token = await AuthService.shared.getStoredToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        do {
            let (_, response) = try await session.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.networkFailure
            }
            
            if httpResponse.statusCode == 401 {
                throw NetworkError.unauthorized
            }
            
            if httpResponse.statusCode >= 400 {
                throw NetworkError.serverError("Failed to delete archive")
            }
            
        } catch {
            if error is NetworkError {
                throw error
            } else {
                throw NetworkError.networkFailure
            }
        }
    }
    
    func restoreArchive(archiveId: String) async throws {
        struct RestoreRequest: Codable {
            let action: String
            let archiveId: String
            
            init(archiveId: String) {
                self.action = "restore"
                self.archiveId = archiveId
            }
        }
        
        struct EmptyResponse: Codable {}
        
        // GET /archive/{archiveId} エンドポイントを使用（復元用）
        guard let url = URL(string: APIConfig.baseURL + APIConfig.archiveDeleteEndpoint + "/\(archiveId)") else {
            throw NetworkError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Add authorization header
        if let token = await AuthService.shared.getStoredToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        do {
            let (_, response) = try await session.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.networkFailure
            }
            
            if httpResponse.statusCode == 401 {
                throw NetworkError.unauthorized
            }
            
            if httpResponse.statusCode >= 400 {
                throw NetworkError.serverError("Failed to restore archive")
            }
            
        } catch {
            if error is NetworkError {
                throw error
            } else {
                throw NetworkError.networkFailure
            }
        }
    }
    
    func getThumbnail(archiveId: String) async throws -> ThumbnailResponse {
        guard let url = URL(string: APIConfig.baseURL + APIConfig.archiveThumbnailEndpoint + "/\(archiveId)/thumbnail") else {
            logger.error("❌ Invalid thumbnail URL for archiveId: \(archiveId)")
            throw NetworkError.invalidURL
        }
        
        logger.info("🖼️ Loading thumbnail for archiveId: \(archiveId)")
        logger.info("🌐 Thumbnail URL: \(url.absoluteString)")
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        
        // Add authorization header
        if let token = await AuthService.shared.getStoredToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        do {
            let (data, response) = try await session.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                logger.error("❌ Invalid HTTP response for thumbnail")
                throw NetworkError.networkFailure
            }
            
            logger.info("📥 Thumbnail response: HTTP \(httpResponse.statusCode), Data size: \(data.count) bytes")
            
            // Debug: Check content type and first few bytes
            if let contentType = httpResponse.value(forHTTPHeaderField: "Content-Type") {
                logger.info("📄 Content-Type: \(contentType)")
            }
            
            // Log first 100 bytes as string to see if it's text instead of image
            if data.count > 0 {
                let previewData = data.prefix(100)
                if let previewString = String(data: previewData, encoding: .utf8) {
                    logger.info("📄 Data preview (text): \(previewString)")
                } else {
                    logger.info("📄 Data preview (binary): \(previewData.map { String(format: "%02x", $0) }.joined(separator: " "))")
                }
            }
            
            if httpResponse.statusCode == 401 {
                logger.error("🚫 Unauthorized access to thumbnail")
                throw NetworkError.unauthorized
            }
            
            if httpResponse.statusCode >= 400 {
                logger.error("❌ Failed to load thumbnail: HTTP \(httpResponse.statusCode)")
                if let responseString = String(data: data, encoding: .utf8) {
                    logger.error("Response: \(responseString)")
                }
                throw NetworkError.serverError("Failed to load thumbnail")
            }
            
            do {
                let thumbnailResponse = try decoder.decode(ThumbnailResponse.self, from: data)
                logger.info("✅ Successfully decoded thumbnail response with URL: \(thumbnailResponse.thumbnailUrl)")
                return thumbnailResponse
            } catch {
                logger.error("❌ Failed to decode thumbnail response: \(error.localizedDescription)")
                throw NetworkError.decodingError
            }
            
        } catch {
            logger.error("❌ Thumbnail loading error: \(error.localizedDescription)")
            if error is NetworkError {
                throw error
            } else {
                throw NetworkError.networkFailure
            }
        }
    }
}
    
    // MARK: - Download API Methods
    func downloadFile(archiveId: String) async throws -> DownloadResponse {
        // GET /archive/{archiveId}?download=true エンドポイントを使用
        guard let url = URL(string: APIConfig.baseURL + APIConfig.archiveDeleteEndpoint + "/\(archiveId)?download=true") else {
            throw NetworkError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Add authorization header
        if let token = await AuthService.shared.getStoredToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        logger.info("📥 Downloading file: \(archiveId)")
        
        do {
            let (data, response) = try await session.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.networkFailure
            }
            
            logger.info("📥 Download response status: \(httpResponse.statusCode)")
            
            if httpResponse.statusCode == 401 {
                throw NetworkError.unauthorized
            }
            
            if httpResponse.statusCode >= 400 {
                if let errorResponse = try? decoder.decode(ErrorResponse.self, from: data) {
                    throw NetworkError.serverError(errorResponse.error)
                } else {
                    throw NetworkError.serverError("Download failed with status code: \(httpResponse.statusCode)")
                }
            }
            
            let downloadResponse = try decoder.decode(DownloadResponse.self, from: data)
            logger.info("✅ Download response received: \(downloadResponse.status)")
            
            return downloadResponse
            
        } catch {
            logger.error("❌ Download failed: \(error.localizedDescription)")
            if error is NetworkError {
                throw error
            } else {
                throw NetworkError.networkFailure
            }
        }
    }
}

// MARK: - Download Response Model
struct DownloadResponse: Codable {
    let status: String
    let message: String?
    let fileName: String?
    let fileSize: Int64?
    let downloadUrl: String?
    let content: String? // Base64 encoded content
    let contentType: String?
    let expiresAt: String?
}