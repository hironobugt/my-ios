import Foundation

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
    
    static let registerEndpoint = "/register"
    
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
    
    private init() {
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        encoder.keyEncodingStrategy = .convertToSnakeCase
    }
    
    // MARK: - Public Generic Request Method
    func request<T: Codable, R: Codable>(
        endpoint: String,
        method: HTTPMethod = .POST,
        body: T? = nil
    ) async throws -> R {
        return try await makeRequest(
            endpoint: endpoint,
            method: method.rawValue,
            body: body,
            responseType: R.self
        )
    }
    
    // MARK: - Public Request Method without body
    func request<R: Codable>(
        endpoint: String,
        method: HTTPMethod = .GET
    ) async throws -> R {
        return try await makeRequest(
            endpoint: endpoint,
            method: method.rawValue,
            body: Optional<String>.none,
            responseType: R.self
        )
    }
    
    // MARK: - Generic Request Method
    private func makeRequest<T: Codable, R: Codable>(
        endpoint: String,
        method: String = "POST",
        body: T? = nil,
        responseType: R.Type
    ) async throws -> R {
        guard let url = URL(string: APIConfig.baseURL + endpoint) else {
            throw NetworkError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Add authorization header if available
        if let token = await AuthService.shared.getStoredToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        if let body = body {
            do {
                request.httpBody = try encoder.encode(body)
            } catch {
                throw NetworkError.decodingError
            }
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
                // Try to decode error response
                if let errorResponse = try? decoder.decode(ErrorResponse.self, from: data) {
                    throw NetworkError.serverError(errorResponse.error)
                } else {
                    throw NetworkError.serverError("Server error with status code: \(httpResponse.statusCode)")
                }
            }
            
            do {
                return try decoder.decode(responseType, from: data)
            } catch {
                print("Decoding error: \(error)")
                print("Response data: \(String(data: data, encoding: .utf8) ?? "Unable to convert to string")")
                throw NetworkError.decodingError
            }
            
        } catch {
            if error is NetworkError {
                throw error
            } else {
                throw NetworkError.networkFailure
            }
        }
    }
    
    // MARK: - Authentication API Methods
    func signIn(username: String, password: String) async throws -> AuthResponse {
        let request = SignInRequest(username: username, password: password)
        return try await makeRequest(
            endpoint: APIConfig.registerEndpoint,
            body: request,
            responseType: AuthResponse.self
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
            responseType: AuthResponse.self
        )
    }
    
    func confirmSignUp(username: String, confirmationCode: String) async throws -> AuthResponse {
        let request = ConfirmSignUpRequest(username: username, confirmationCode: confirmationCode)
        return try await makeRequest(
            endpoint: APIConfig.registerEndpoint,
            body: request,
            responseType: AuthResponse.self
        )
    }
    
    func resendConfirmation(username: String) async throws -> AuthResponse {
        let request = ResendConfirmationRequest(username: username)
        return try await makeRequest(
            endpoint: APIConfig.registerEndpoint,
            body: request,
            responseType: AuthResponse.self
        )
    }
    
    func forgotPassword(username: String) async throws -> AuthResponse {
        let request = ForgotPasswordRequest(username: username)
        return try await makeRequest(
            endpoint: APIConfig.registerEndpoint,
            body: request,
            responseType: AuthResponse.self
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
            responseType: AuthResponse.self
        )
    }
    
    // MARK: - Archive API Methods
    func getArchives(
        limit: Int = 20,
        lastEvaluatedKey: String? = nil,
        sortBy: String = "uploadTimestamp",
        sortOrder: String = "desc"
    ) async throws -> ArchiveListResponse {
        var components = URLComponents(string: APIConfig.baseURL + "/list")!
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
        
        let request = DeleteRequest(archiveId: archiveId)
        let _: EmptyResponse = try await makeRequest(
            endpoint: "/delete",
            body: request,
            responseType: EmptyResponse.self
        )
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
        
        let request = RestoreRequest(archiveId: archiveId)
        let _: EmptyResponse = try await makeRequest(
            endpoint: "/restore",
            body: request,
            responseType: EmptyResponse.self
        )
    }
    
    func getThumbnail(archiveId: String) async throws -> Data {
        guard let url = URL(string: APIConfig.baseURL + "/thumbnail/\(archiveId)") else {
            throw NetworkError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        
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
                throw NetworkError.serverError("Failed to load thumbnail")
            }
            
            return data
            
        } catch {
            if error is NetworkError {
                throw error
            } else {
                throw NetworkError.networkFailure
            }
        }
    }
}
