import Foundation

// MARK: - User Models
struct User: Codable, Identifiable {
    let id: String
    let username: String
    let email: String
    let emailVerified: Bool
    
    enum CodingKeys: String, CodingKey {
        case id = "userId"
        case username, email, emailVerified
    }
}

// MARK: - Authentication Request Models
struct SignInRequest: Codable {
    let action: String
    let username: String
    let password: String
    
    init(username: String, password: String) {
        self.action = "login"
        self.username = username
        self.password = password
    }
}

struct SignUpRequest: Codable {
    let action: String
    let username: String
    let password: String
    let email: String
    let givenName: String?
    let familyName: String?
    
    init(username: String, password: String, email: String, givenName: String? = nil, familyName: String? = nil) {
        self.action = "register"
        self.username = username
        self.password = password
        self.email = email
        self.givenName = givenName
        self.familyName = familyName
    }
}

struct ConfirmSignUpRequest: Codable {
    let action: String
    let username: String
    let confirmationCode: String
    
    init(username: String, confirmationCode: String) {
        self.action = "confirm"
        self.username = username
        self.confirmationCode = confirmationCode
    }
}

struct ResendConfirmationRequest: Codable {
    let action: String
    let username: String
    
    init(username: String) {
        self.action = "resend"
        self.username = username
    }
}

struct ForgotPasswordRequest: Codable {
    let action: String
    let username: String
    
    init(username: String) {
        self.action = "forgot-password"
        self.username = username
    }
}

struct ResetPasswordRequest: Codable {
    let action: String
    let username: String
    let confirmationCode: String
    let newPassword: String
    
    init(username: String, confirmationCode: String, newPassword: String) {
        self.action = "reset-password"
        self.username = username
        self.confirmationCode = confirmationCode
        self.newPassword = newPassword
    }
}

// MARK: - Authentication Response Models
struct AuthResponse: Codable {
    let message: String
    let token: String?
    let refreshToken: String?
    let user: User?
    let userId: String?
    let username: String?
    let email: String?
    let confirmationRequired: Bool?
    let confirmed: Bool?
    let passwordReset: Bool?
    let nextStep: String?
}

struct ErrorResponse: Codable {
    let error: String
}

// MARK: - Authentication State
enum AuthState {
    case unauthenticated
    case authenticated(User)
    case needsConfirmation(username: String)
    case needsPasswordReset(username: String)
}
