import Foundation

// MARK: - Auth Service
@MainActor
class AuthService: ObservableObject {
    static let shared = AuthService()
    
    @Published var authState: AuthState = .unauthenticated
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var successMessage: String?
    
    private let apiService = APIService.shared
    private let keychain = KeychainService.shared
    
    // UserDefaults keys
    private let pendingUsernameKey = "pendingUsername"
    private let pendingResetUsernameKey = "pendingResetUsername"
    private let currentUserKey = "currentUser"
    
    private init() {
        restoreAuthState()
    }
    
    // MARK: - State Management
    private func restoreAuthState() {
        Task {
            // Check if user has valid token
            if let _ = await getStoredToken(),
               let userData = UserDefaults.standard.data(forKey: currentUserKey),
               let user = try? JSONDecoder().decode(User.self, from: userData) {
                authState = .authenticated(user)
            } else {
                // Check for pending states
                if let pendingUsername = UserDefaults.standard.string(forKey: pendingUsernameKey) {
                    authState = .needsConfirmation(username: pendingUsername)
                } else if let pendingResetUsername = UserDefaults.standard.string(forKey: pendingResetUsernameKey) {
                    authState = .needsPasswordReset(username: pendingResetUsername)
                } else {
                    authState = .unauthenticated
                }
            }
        }
    }
    
    private func saveUser(_ user: User) {
        if let userData = try? JSONEncoder().encode(user) {
            UserDefaults.standard.set(userData, forKey: currentUserKey)
        }
    }
    
    private func clearUserData() {
        UserDefaults.standard.removeObject(forKey: currentUserKey)
        UserDefaults.standard.removeObject(forKey: pendingUsernameKey)
        UserDefaults.standard.removeObject(forKey: pendingResetUsernameKey)
        Task {
            await keychain.deleteToken()
        }
    }
    
    // MARK: - Token Management
    func getStoredToken() async -> String? {
        return await keychain.getToken()
    }
    
    private func saveToken(_ token: String) async {
        await keychain.saveToken(token)
    }
    
    // MARK: - Authentication Methods
    func signIn(username: String, password: String) async {
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await apiService.signIn(username: username, password: password)
            
            if let token = response.token, let user = response.user {
                await saveToken(token)
                saveUser(user)
                authState = .authenticated(user)
                successMessage = response.message
            } else {
                errorMessage = "Invalid response from server"
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func signUp(
        username: String,
        password: String,
        email: String,
        givenName: String? = nil,
        familyName: String? = nil
    ) async {
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await apiService.signUp(
                username: username,
                password: password,
                email: email,
                givenName: givenName,
                familyName: familyName
            )
            
            if response.confirmationRequired == true {
                UserDefaults.standard.set(username, forKey: pendingUsernameKey)
                authState = .needsConfirmation(username: username)
                successMessage = response.message
            } else {
                errorMessage = "Unexpected response from server"
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func confirmSignUp(confirmationCode: String) async {
        guard case .needsConfirmation(let username) = authState else { return }
        
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await apiService.confirmSignUp(
                username: username,
                confirmationCode: confirmationCode
            )
            
            UserDefaults.standard.removeObject(forKey: pendingUsernameKey)
            authState = .unauthenticated
            successMessage = response.message
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func resendConfirmation() async {
        guard case .needsConfirmation(let username) = authState else { return }
        
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await apiService.resendConfirmation(username: username)
            successMessage = response.message
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func forgotPassword(username: String) async {
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await apiService.forgotPassword(username: username)
            UserDefaults.standard.set(username, forKey: pendingResetUsernameKey)
            authState = .needsPasswordReset(username: username)
            successMessage = response.message
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func resetPassword(confirmationCode: String, newPassword: String) async {
        guard case .needsPasswordReset(let username) = authState else { return }
        
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await apiService.resetPassword(
                username: username,
                confirmationCode: confirmationCode,
                newPassword: newPassword
            )
            
            UserDefaults.standard.removeObject(forKey: pendingResetUsernameKey)
            authState = .unauthenticated
            successMessage = response.message
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func signOut() {
        clearUserData()
        authState = .unauthenticated
        successMessage = "Signed out successfully"
    }
    
    // MARK: - Helper Methods
    func clearMessages() {
        errorMessage = nil
        successMessage = nil
    }
    
    var isAuthenticated: Bool {
        if case .authenticated = authState {
            return true
        }
        return false
    }
    
    var currentUser: User? {
        if case .authenticated(let user) = authState {
            return user
        }
        return nil
    }
}
