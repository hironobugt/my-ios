import SwiftUI

struct RegisterView: View {
    @StateObject private var authService = AuthService.shared
    @Environment(\.presentationMode) var presentationMode
    
    @State private var username = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var givenName = ""
    @State private var familyName = ""
    
    @State private var showingAlert = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // Title
                    Text("Create Account")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .padding(.bottom, 20)
                    
                    // Registration Form
                    VStack(spacing: 16) {
                        // Username Field
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Username *")
                                .font(.headline)
                                .foregroundColor(.secondary)
                            
                            TextField("Enter username", text: $username)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        
                        // Email Field
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Email Address *")
                                .font(.headline)
                                .foregroundColor(.secondary)
                            
                            TextField("Enter email address", text: $email)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.emailAddress)
                        }
                        
                        // Given Name Field
                        VStack(alignment: .leading, spacing: 4) {
                            Text("First Name")
                                .font(.headline)
                                .foregroundColor(.secondary)
                            
                            TextField("Enter first name", text: $givenName)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                                .textInputAutocapitalization(.words)
                        }
                        
                        // Family Name Field
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Last Name")
                                .font(.headline)
                                .foregroundColor(.secondary)
                            
                            TextField("Enter last name", text: $familyName)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                                .textInputAutocapitalization(.words)
                        }
                        
                        // Password Field
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Password *")
                                .font(.headline)
                                .foregroundColor(.secondary)
                            
                            SecureField("Enter password", text: $password)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                            
                            Text("Password must be at least 8 characters with uppercase, lowercase, and number")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        
                        // Confirm Password Field
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Confirm Password *")
                                .font(.headline)
                                .foregroundColor(.secondary)
                            
                            SecureField("Confirm password", text: $confirmPassword)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                            
                            if !password.isEmpty && !confirmPassword.isEmpty && password != confirmPassword {
                                Text("Passwords do not match")
                                    .font(.caption)
                                    .foregroundColor(.red)
                            }
                        }
                    }
                    
                    // Register Button
                    Button(action: {
                        Task {
                            await signUp()
                        }
                    }) {
                        HStack {
                            if authService.isLoading {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .scaleEffect(0.8)
                            } else {
                                Text("Create Account")
                                    .fontWeight(.semibold)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .foregroundColor(.white)
                        .background(
                            isFormValid ? Color.blue : Color.gray
                        )
                        .cornerRadius(10)
                    }
                    .disabled(!isFormValid || authService.isLoading)
                    
                    // Terms and Privacy
                    Text("By creating an account, you agree to our Terms of Service and Privacy Policy")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    Spacer()
                }
                .padding(.horizontal, 24)
            }
            .navigationTitle("Sign Up")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(false)
            .onReceive(authService.$errorMessage) { errorMessage in
                if let errorMessage = errorMessage {
                    alertTitle = "Error"
                    alertMessage = errorMessage
                    showingAlert = true
                    authService.clearMessages()
                }
            }
            .onReceive(authService.$successMessage) { successMessage in
                if let successMessage = successMessage {
                    alertTitle = "Success"
                    alertMessage = successMessage
                    showingAlert = true
                    authService.clearMessages()
                }
            }
            .alert(alertTitle, isPresented: $showingAlert) {
                Button("OK") {
                    // If registration was successful, navigate to confirmation
                    if alertTitle == "Success" {
                        // The AuthService will handle state change to needsConfirmation
                    }
                }
            } message: {
                Text(alertMessage)
            }
        }
    }
    
    private var isFormValid: Bool {
        return !username.isEmpty &&
               !email.isEmpty &&
               !password.isEmpty &&
               !confirmPassword.isEmpty &&
               password == confirmPassword &&
               password.count >= 8 &&
               isValidEmail(email)
    }
    
    private func isValidEmail(_ email: String) -> Bool {
        let emailRegex = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}"
        let emailPredicate = NSPredicate(format:"SELF MATCHES %@", emailRegex)
        return emailPredicate.evaluate(with: email)
    }
    
    private func signUp() async {
        await authService.signUp(
            username: username,
            password: password,
            email: email,
            givenName: givenName.isEmpty ? nil : givenName,
            familyName: familyName.isEmpty ? nil : familyName
        )
    }
}

struct RegisterView_Previews: PreviewProvider {
    static var previews: some View {
        RegisterView()
    }
}
