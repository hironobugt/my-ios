import SwiftUI

struct ConfirmationView: View {
    @StateObject private var authService = AuthService.shared
    @Environment(\.presentationMode) var presentationMode
    
    let username: String
    let isPasswordReset: Bool
    
    @State private var confirmationCode = ""
    @State private var newPassword = ""
    @State private var confirmNewPassword = ""
    @State private var showingAlert = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    
    init(username: String, isPasswordReset: Bool = false) {
        self.username = username
        self.isPasswordReset = isPasswordReset
    }
    
    var body: some View {
        VStack(spacing: 20) {
            // Title and Description
            VStack(spacing: 10) {
                Text(isPasswordReset ? "Reset Password" : "Verify Email")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                
                Text(isPasswordReset ?
                     "Enter the verification code sent to your email and set a new password." :
                     "We've sent a verification code to your email address. Please enter it below to confirm your account.")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                
                Text("Username: \(username)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.top, 5)
            }
            .padding(.bottom, 20)
            
            // Confirmation Code Field
            VStack(alignment: .leading, spacing: 4) {
                Text("Verification Code")
                    .font(.headline)
                    .foregroundColor(.secondary)
                
                TextField("Enter 6-digit code", text: $confirmationCode)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.title2)
                    .onChange(of: confirmationCode) { _, newValue in
                        // Limit to 6 digits
                        if newValue.count > 6 {
                            confirmationCode = String(newValue.prefix(6))
                        }
                    }
            }
            
            // Password fields for reset password flow
            if isPasswordReset {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("New Password")
                            .font(.headline)
                            .foregroundColor(.secondary)
                        
                        SecureField("Enter new password", text: $newPassword)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                        
                        Text("Password must be at least 8 characters with uppercase, lowercase, and number")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Confirm New Password")
                            .font(.headline)
                            .foregroundColor(.secondary)
                        
                        SecureField("Confirm new password", text: $confirmNewPassword)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                        
                        if !newPassword.isEmpty && !confirmNewPassword.isEmpty && newPassword != confirmNewPassword {
                            Text("Passwords do not match")
                                .font(.caption)
                                .foregroundColor(.red)
                        }
                    }
                }
            }
            
            // Confirm Button
            Button(action: {
                Task {
                    await confirm()
                }
            }) {
                HStack {
                    if authService.isLoading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .scaleEffect(0.8)
                    } else {
                        Text(isPasswordReset ? "Reset Password" : "Verify")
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
            
            // Resend Code Button
            if !isPasswordReset {
                Button(action: {
                    Task {
                        await resendCode()
                    }
                }) {
                    Text("Didn't receive code? Resend")
                        .font(.footnote)
                        .foregroundColor(.blue)
                }
                .disabled(authService.isLoading)
            }
            
            Spacer()
        }
        .padding(.horizontal, 24)
        .navigationTitle(isPasswordReset ? "Reset Password" : "Verify Email")
        .navigationBarTitleDisplayMode(.inline)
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
                if alertTitle == "Success" {
                    presentationMode.wrappedValue.dismiss()
                }
            }
        } message: {
            Text(alertMessage)
        }
    }
    
    private var isFormValid: Bool {
        let codeValid = confirmationCode.count == 6
        
        if isPasswordReset {
            return codeValid &&
                   !newPassword.isEmpty &&
                   !confirmNewPassword.isEmpty &&
                   newPassword == confirmNewPassword &&
                   newPassword.count >= 8
        } else {
            return codeValid
        }
    }
    
    private func confirm() async {
        if isPasswordReset {
            await authService.resetPassword(
                confirmationCode: confirmationCode,
                newPassword: newPassword
            )
        } else {
            await authService.confirmSignUp(confirmationCode: confirmationCode)
        }
    }
    
    private func resendCode() async {
        await authService.resendConfirmation()
    }
}

struct ConfirmationView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            ConfirmationView(username: "testuser", isPasswordReset: false)
        }
    }
}
