import SwiftUI

struct ContentView: View {
    @StateObject private var authService = AuthService.shared
    
    var body: some View {
        Group {
            switch authService.authState {
            case .unauthenticated:
                LoginView()
                
            case .authenticated:
                MainView()
                
            case .needsConfirmation(let username):
                NavigationView {
                    ConfirmationView(username: username, isPasswordReset: false)
                }
                
            case .needsPasswordReset(let username):
                NavigationView {
                    ConfirmationView(username: username, isPasswordReset: true)
                }
            }
        }
    }
}

#Preview {
    ContentView()
}