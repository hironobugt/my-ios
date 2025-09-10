import Foundation
import UIKit
import BackgroundTasks

// MARK: - Background Task Service
@MainActor
class BackgroundTaskService: ObservableObject {
    static let shared = BackgroundTaskService()
    
    // Background task identifiers
    private let backgroundAppRefreshTaskID = "com.example.Glaiceon.background-app-refresh"
    private let backgroundProcessingTaskID = "com.example.Glaiceon.background-processing"
    
    @Published var isBackgroundRefreshEnabled = false
    
    private init() {
        checkBackgroundRefreshStatus()
        setupNotifications()
    }
    
    // MARK: - Setup
    func registerBackgroundTasks() {
        // Register background app refresh task
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: backgroundAppRefreshTaskID,
            using: nil
        ) { [weak self] task in
            self?.handleBackgroundAppRefresh(task: task as! BGAppRefreshTask)
        }
        
        // Register background processing task
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: backgroundProcessingTaskID,
            using: nil
        ) { [weak self] task in
            self?.handleBackgroundProcessing(task: task as! BGProcessingTask)
        }
        
        print("🔄 Background tasks registered")
    }
    
    private func setupNotifications() {
        // Monitor app state changes
        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                print("📱 App entered background - scheduling tasks")
                self?.scheduleBackgroundTasks()
                
                // Perform immediate background work
                self?.performImmediateBackgroundWork()
            }
        }
        
        NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                print("📱 App entering foreground - checking status")
                self?.checkBackgroundRefreshStatus()
                
                // Perform immediate sync when app becomes active
                await self?.performQuickSync()
            }
        }
        
        // Monitor significant time changes (device wake up, etc.)
        NotificationCenter.default.addObserver(
            forName: UIApplication.significantTimeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                print("📱 Significant time change - scheduling tasks")
                self?.scheduleBackgroundTasks()
            }
        }
    }
    
    // MARK: - Background Refresh Status
    private func checkBackgroundRefreshStatus() {
        isBackgroundRefreshEnabled = UIApplication.shared.backgroundRefreshStatus == .available
        print("📱 Background refresh status: \(UIApplication.shared.backgroundRefreshStatus.rawValue)")
    }
    
    // MARK: - Schedule Background Tasks
    func scheduleBackgroundTasks() {
        guard FileMonitorService.shared.autoUploadSettings.isEnabled else {
            print("⏸️ Auto upload disabled, not scheduling background tasks")
            return
        }
        
        scheduleBackgroundAppRefresh()
        scheduleBackgroundProcessing()
    }
    
    private func scheduleBackgroundAppRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: backgroundAppRefreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 5 * 60) // 5 minutes (more frequent)
        
        do {
            try BGTaskScheduler.shared.submit(request)
            print("✅ Background app refresh scheduled for \(request.earliestBeginDate?.formatted() ?? "unknown")")
        } catch {
            print("❌ Failed to schedule background app refresh: \(error)")
        }
    }
    
    private func scheduleBackgroundProcessing() {
        let request = BGProcessingTaskRequest(identifier: backgroundProcessingTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 10 * 60) // 10 minutes (more frequent)
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = false
        
        do {
            try BGTaskScheduler.shared.submit(request)
            print("✅ Background processing scheduled for \(request.earliestBeginDate?.formatted() ?? "unknown")")
        } catch {
            print("❌ Failed to schedule background processing: \(error)")
        }
    }
    
    // MARK: - Handle Background Tasks
    private func handleBackgroundAppRefresh(task: BGAppRefreshTask) {
        print("🔄 Background app refresh started")
        
        // Schedule the next background app refresh
        scheduleBackgroundAppRefresh()
        
        task.expirationHandler = {
            print("⏰ Background app refresh expired")
            task.setTaskCompleted(success: false)
        }
        
        Task {
            do {
                await performQuickSync()
                print("✅ Background app refresh completed")
                task.setTaskCompleted(success: true)
            } catch {
                print("❌ Background app refresh failed: \(error)")
                task.setTaskCompleted(success: false)
            }
        }
    }
    
    private func handleBackgroundProcessing(task: BGProcessingTask) {
        print("🔄 Background processing started")
        
        // Schedule the next background processing
        scheduleBackgroundProcessing()
        
        task.expirationHandler = {
            print("⏰ Background processing expired")
            task.setTaskCompleted(success: false)
        }
        
        Task {
            do {
                await performFullSync()
                print("✅ Background processing completed")
                task.setTaskCompleted(success: true)
            } catch {
                print("❌ Background processing failed: \(error)")
                task.setTaskCompleted(success: false)
            }
        }
    }
    
    // MARK: - Sync Operations
    private func performQuickSync() async {
        print("🚀 Performing quick sync...")
        
        // Simple file scan
        await FileMonitorService.shared.scanForNewFiles()
    }
    
    private func performFullSync() async {
        print("🚀 Performing full sync...")
        
        // Full scan for new files
        await FileMonitorService.shared.scanForNewFiles()
        
        // Process any pending uploads
        await processBackgroundUploads()
    }
    
    private func processBackgroundUploads() async {
        // Check if there are pending uploads
        await MainActor.run {
            let uploadService = UploadService.shared
            let pendingUploads = uploadService.uploadQueue.filter { 
                $0.status == .waiting || $0.status == .failed 
            }
            
            if !pendingUploads.isEmpty {
                print("📤 Processing \(pendingUploads.count) pending uploads in background")
                
                // Process upload queue
                Task {
                    await uploadService.startUploading()
                }
            }
        }
    }
    
    // MARK: - Manual Trigger
    func triggerBackgroundSync() {
        Task {
            await performQuickSync()
        }
    }
    
    // MARK: - Immediate Background Work
    private func performImmediateBackgroundWork() {
        // Use background task to perform immediate work when app goes to background
        var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
        
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "ImmediateSync") {
            // Cleanup when time expires
            UIApplication.shared.endBackgroundTask(backgroundTaskID)
            backgroundTaskID = .invalid
        }
        
        Task {
            // Perform quick sync
            await performQuickSync()
            
            // End background task
            if backgroundTaskID != .invalid {
                UIApplication.shared.endBackgroundTask(backgroundTaskID)
                backgroundTaskID = .invalid
            }
        }
    }
    
    // MARK: - Settings
    func openBackgroundAppRefreshSettings() {
        if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(settingsUrl)
        }
    }
    
    // MARK: - Force Background Execution
    func forceBackgroundExecution() {
        // Cancel existing tasks
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: backgroundAppRefreshTaskID)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: backgroundProcessingTaskID)
        
        // Schedule immediate execution
        let request = BGAppRefreshTaskRequest(identifier: backgroundAppRefreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 1) // 1 second
        
        do {
            try BGTaskScheduler.shared.submit(request)
            print("✅ Forced immediate background execution scheduled")
        } catch {
            print("❌ Failed to force background execution: \(error)")
        }
    }
}