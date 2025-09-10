import SwiftUI
import StripePaymentSheet
import BackgroundTasks

@main
struct GlaiceonApp: App {
    @StateObject private var backgroundTaskService = BackgroundTaskService.shared
    
    init() {
        // Configure Stripe on app launch
        StripeConfiguration.configure()
        
        // Register background tasks
        BackgroundTaskService.shared.registerBackgroundTasks()
        
        // Start auto upload monitoring if enabled
        Task { @MainActor in
            let fileMonitor = FileMonitorService.shared
            if fileMonitor.autoUploadSettings.isEnabled {
                fileMonitor.startMonitoring()
            }
        }
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(backgroundTaskService)
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                    // Schedule background tasks when app enters background
                    Task { @MainActor in
                        backgroundTaskService.scheduleBackgroundTasks()
                    }
                }
        }
    }
}