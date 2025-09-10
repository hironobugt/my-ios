import SwiftUI

struct ForgotPasswordView: View {
    @StateObject private var authService = AuthService.shared
    @Environment(\.presentationMode) var presentationMode
    
    @State private var username = ""
    @State private var showingAlert = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    
    var body: some View {
        VStack(spacing: 20) {
            // Title and Description
            VStack(spacing: 10) {
                Text("Reset Password")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                
                Text("Enter your username or email address and we'll send you a verification code to reset your password.")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            .padding(.bottom, 20)
            
            // Username Field
            VStack(alignment: .leading, spacing: 4) {
                Text("Username or Email")
                    .font(.headline)
                    .foregroundColor(.secondary)
                
                TextField("Enter username or email", text: $username)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
            }
            
            // Send Code Button
            Button(action: {
                Task {
                    await sendResetCode()
                }
            }) {
                HStack {
                    if authService.isLoading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .scaleEffect(0.8)
                    } else {
                        Text("Send Reset Code")
                            .fontWeight(.semibold)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .foregroundColor(.white)
                .background(
                    (username.isEmpty || authService.isLoading) ?
                    Color.gray : Color.blue
                )
                .cornerRadius(10)
            }
            .disabled(username.isEmpty || authService.isLoading)
            
            Spacer()
        }
        .padding(.horizontal, 24)
        .navigationTitle("Forgot Password")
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
                    // The AuthService will handle state change to needsPasswordReset
                    presentationMode.wrappedValue.dismiss()
                }
            }
        } message: {
            Text(alertMessage)
        }
    }
    
    private func sendResetCode() async {
        await authService.forgotPassword(username: username)
    }
}

struct ForgotPasswordView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            ForgotPasswordView()
        }
    }
}
