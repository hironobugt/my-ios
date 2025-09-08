import SwiftUI

@main
struct GlaiceonApp: App {
    init() {
        // Configure Stripe on app launch
        StripeConfiguration.configure()
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
