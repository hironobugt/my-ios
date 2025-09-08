import SwiftUI

struct LoginView: View {
    @StateObject private var authService = AuthService.shared
    @State private var username = ""
    @State private var password = ""
    @State private var showingAlert = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // Logo/Title
                VStack(spacing: 10) {
                    Image(systemName: "archivebox.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.blue)
                    
                    Text("Glaceon Archive")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .foregroundColor(.primary)
                }
                .padding(.bottom, 40)
                
                // Login Form
                VStack(spacing: 16) {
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
                    
                    // Password Field
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Password")
                            .font(.headline)
                            .foregroundColor(.secondary)
                        
                        SecureField("Enter password", text: $password)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                    }
                }
                
                // Sign In Button
                Button(action: {
                    Task {
                        await signIn()
                    }
                }) {
                    HStack {
                        if authService.isLoading {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                .scaleEffect(0.8)
                        } else {
                            Text("Sign In")
                                .fontWeight(.semibold)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .foregroundColor(.white)
                    .background(
                        (username.isEmpty || password.isEmpty || authService.isLoading) ?
                        Color.gray : Color.blue
                    )
                    .cornerRadius(10)
                }
                .disabled(username.isEmpty || password.isEmpty || authService.isLoading)
                
                // Navigation Links
                HStack {
                    NavigationLink(destination: ForgotPasswordView()) {
                        Text("Forgot Password?")
                            .font(.footnote)
                            .foregroundColor(.blue)
                    }
                    
                    Spacer()
                    
                    NavigationLink(destination: RegisterView()) {
                        Text("Sign Up")
                            .font(.footnote)
                            .foregroundColor(.blue)
                    }
                }
                .disabled(authService.isLoading)
                
                Spacer()
            }
            .padding(.horizontal, 24)
            .navigationTitle("")
            .navigationBarHidden(true)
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
                Button("OK") { }
            } message: {
                Text(alertMessage)
            }
        }
    }
    
    private func signIn() async {
        await authService.signIn(username: username, password: password)
    }
}

struct LoginView_Previews: PreviewProvider {
    static var previews: some View {
        LoginView()
    }
}
