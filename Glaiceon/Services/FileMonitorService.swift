import Foundation
import UIKit
import Photos
import Combine
import UniformTypeIdentifiers

// MARK: - File Monitor Service
@MainActor
class FileMonitorService: NSObject, ObservableObject, PHPhotoLibraryChangeObserver {
    static let shared = FileMonitorService()
    
    @Published var autoUploadSettings = AutoUploadSettings.default
    @Published var isMonitoring = false
    @Published var discoveredFiles: [FileItem] = []
    
    // Use nonisolated storage for observer references to avoid Sendable issues
    nonisolated(unsafe) private var photoLibraryObserver: NSObjectProtocol?
    nonisolated(unsafe) private var documentObserver: NSObjectProtocol?
    private var cancellables = Set<AnyCancellable>()
    private var lastPhotoCheck = Date()
    private var lastDocumentCheck = Date()
    private var documentTimer: Timer?
    
    // UserDefaults keys
    private let settingsKey = "AutoUploadSettings"
    private let lastPhotoCheckKey = "LastPhotoCheck"
    private let lastDocumentCheckKey = "LastDocumentCheck"
    
    override init() {
        super.init()
        loadSettings()
        setupNotifications()
        
        // Ensure cleanup when app terminates
        NotificationCenter.default.addObserver(
            forName: UIApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.stopMonitoring()
            }
        }
    }
    
    // MARK: - Settings Management
    func loadSettings() {
        if let data = UserDefaults.standard.data(forKey: settingsKey),
           let settings = try? JSONDecoder().decode(AutoUploadSettings.self, from: data) {
            autoUploadSettings = settings
        }
        
        lastPhotoCheck = UserDefaults.standard.object(forKey: lastPhotoCheckKey) as? Date ?? Date()
        lastDocumentCheck = UserDefaults.standard.object(forKey: lastDocumentCheckKey) as? Date ?? Date()
    }
    
    func saveSettings() {
        if let data = try? JSONEncoder().encode(autoUploadSettings) {
            UserDefaults.standard.set(data, forKey: settingsKey)
        }
        UserDefaults.standard.set(lastPhotoCheck, forKey: lastPhotoCheckKey)
        UserDefaults.standard.set(lastDocumentCheck, forKey: lastDocumentCheckKey)
    }
    
    func updateSettings(_ settings: AutoUploadSettings) {
        autoUploadSettings = settings
        saveSettings()
        
        if settings.isEnabled && !isMonitoring {
            startMonitoring()
        } else if !settings.isEnabled && isMonitoring {
            stopMonitoring()
        }
    }
    
    // MARK: - Monitoring Control
    func startMonitoring() {
        guard autoUploadSettings.isEnabled else { return }
        
        // Request photo library permission first
        Task {
            await requestPhotoLibraryPermission()
            await MainActor.run {
                self.isMonitoring = true
                self.setupPhotoLibraryMonitoring()
                self.setupDocumentMonitoring()
                
                // Initial scan
                Task {
                    await self.scanForNewFiles()
                }
            }
        }
    }
    
    private func requestPhotoLibraryPermission() async {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        
        if status == .notDetermined {
            let newStatus = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            print("📸 Photo library permission: \(newStatus.rawValue)")
        }
    }
    
    func stopMonitoring() {
        isMonitoring = false
        removeObservers()
        
        // Stop document timer
        documentTimer?.invalidate()
        documentTimer = nil
    }
    
    private func setupNotifications() {
        // App lifecycle notifications
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    if self?.isMonitoring == true {
                        await self?.scanForNewFiles()
                    }
                }
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Photo Library Monitoring
    private func setupPhotoLibraryMonitoring() {
        guard autoUploadSettings.allowedFileTypes.contains("public.image") ||
              autoUploadSettings.allowedFileTypes.contains("public.movie") else { return }
        
        // Register as photo library change observer
        PHPhotoLibrary.shared().register(self)
        
        print("📸 Photo library monitoring started")
    }
    
    private func checkForNewPhotos() async {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized else { 
            print("📸 Photo library access not authorized: \(status.rawValue)")
            return 
        }
        
        do {
            let fetchOptions = PHFetchOptions()
            fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            fetchOptions.predicate = NSPredicate(format: "creationDate > %@", lastPhotoCheck as NSDate)
            
            let assets = PHAsset.fetchAssets(with: fetchOptions)
            var newFiles: [FileItem] = []
            
            assets.enumerateObjects { [weak self] asset, _, _ in
                guard let self = self else { return }
                
                let isValidType = (asset.mediaType == .image && self.autoUploadSettings.allowedFileTypes.contains("public.image")) ||
                                 (asset.mediaType == .video && self.autoUploadSettings.allowedFileTypes.contains("public.movie"))
                
                if isValidType {
                    if let fileItem = self.createFileItem(from: asset) {
                        newFiles.append(fileItem)
                    }
                }
            }
            
            if !newFiles.isEmpty {
                await MainActor.run {
                    discoveredFiles.append(contentsOf: newFiles)
                    lastPhotoCheck = Date()
                    saveSettings()
                    
                    // Auto-upload discovered files
                    Task {
                        await self.autoUploadFiles(newFiles)
                    }
                }
            }
        } catch {
            print("❌ Error checking for new photos: \(error)")
        }
    }
    
    private func createFileItem(from asset: PHAsset) -> FileItem? {
        do {
            let resources = PHAssetResource.assetResources(for: asset)
            guard let resource = resources.first else { return nil }
            
            let fileName = resource.originalFilename
            let mimeType = asset.mediaType == .image ? "image/jpeg" : "video/mp4"
            
            // Create a temporary URL (in real implementation, you'd get the actual file)
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            
            // Safely get file size
            let fileSize: Int64
            if let sizeValue = resource.value(forKey: "fileSize") as? NSNumber {
                fileSize = sizeValue.int64Value
            } else {
                fileSize = 0
            }
            
            return FileItem(
                url: tempURL,
                name: fileName,
                size: fileSize,
                mimeType: mimeType,
                createdDate: asset.creationDate ?? Date(),
                modifiedDate: asset.modificationDate ?? Date(),
                isDirectory: false
            )
        } catch {
            print("❌ Error creating FileItem from asset: \(error)")
            return nil
        }
    }
    
    // MARK: - Document Monitoring
    private func setupDocumentMonitoring() {
        // Stop existing timer
        documentTimer?.invalidate()
        
        // In a real implementation, you would use file system monitoring
        // For now, we'll use periodic checking
        documentTimer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            Task {
                await self?.checkForNewDocuments()
            }
        }
    }
    
    private func checkForNewDocuments() async {
        let fileManager = FileManager.default
        let documentsPath = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
        
        guard let documentsPath = documentsPath else { return }
        
        do {
            let contents = try fileManager.contentsOfDirectory(
                at: documentsPath,
                includingPropertiesForKeys: [.creationDateKey, .fileSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            )
            
            var newFiles: [FileItem] = []
            
            for url in contents {
                let attributes = try url.resourceValues(forKeys: [.creationDateKey, .fileSizeKey, .contentModificationDateKey, .isDirectoryKey])
                
                guard let creationDate = attributes.creationDate,
                      creationDate > lastDocumentCheck,
                      !(attributes.isDirectory ?? false) else { continue }
                
                let size = Int64(attributes.fileSize ?? 0)
                guard size <= autoUploadSettings.maxFileSize else { continue }
                
                let mimeType = url.mimeType() ?? "application/octet-stream"
                
                let fileItem = FileItem(
                    url: url,
                    name: url.lastPathComponent,
                    size: size,
                    mimeType: mimeType,
                    createdDate: creationDate,
                    modifiedDate: attributes.contentModificationDate ?? creationDate,
                    isDirectory: false
                )
                
                newFiles.append(fileItem)
            }
            
            if !newFiles.isEmpty {
                await MainActor.run {
                    discoveredFiles.append(contentsOf: newFiles)
                    lastDocumentCheck = Date()
                    saveSettings()
                    
                    // Auto-upload discovered files
                    Task {
                        await self.autoUploadFiles(newFiles)
                    }
                }
            }
            
        } catch {
            print("Error checking for new documents: \(error)")
        }
    }
    
    // MARK: - Manual Scan
    func scanForNewFiles() async {
        await checkForNewPhotos()
        await checkForNewDocuments()
    }
    
    // MARK: - Cleanup
    private func removeObservers() {
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
        
        if let observer = photoLibraryObserver {
            NotificationCenter.default.removeObserver(observer)
            photoLibraryObserver = nil
        }
        
        if let observer = documentObserver {
            NotificationCenter.default.removeObserver(observer)
            documentObserver = nil
        }
    }
    
    // MARK: - PHPhotoLibraryChangeObserver
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in
            print("📸 Photo library changed - checking for new photos")
            await checkForNewPhotos()
            
            // Schedule immediate background task if app goes to background
            if UIApplication.shared.applicationState == .background {
                BackgroundTaskService.shared.scheduleBackgroundTasks()
            }
        }
    }
    
    // MARK: - Auto Upload
    private func autoUploadFiles(_ files: [FileItem]) async {
        guard !files.isEmpty else { return }
        
        print("🚀 Auto-uploading \(files.count) files")
        
        let uploadService = UploadService.shared
        
        for file in files {
            // Convert to actual file data for upload
            if let actualFile = await convertToActualFile(file) {
                let fileName = actualFile.name
                let description = "Auto-uploaded on \(Date().formatted())"
                let category = autoUploadSettings.autoCategory.isEmpty ? "Auto Upload" : autoUploadSettings.autoCategory
                
                await MainActor.run {
                    uploadService.addToQueue(actualFile, fileName: fileName, description: description, category: category)
                }
            }
        }
    }
    
    private func convertToActualFile(_ fileItem: FileItem) async -> FileItem? {
        // For photos from photo library, we need to export the actual file
        if fileItem.mimeType.starts(with: "image/") {
            return await exportPhotoAsset(fileItem)
        } else if fileItem.mimeType.starts(with: "video/") {
            return await exportVideoAsset(fileItem)
        } else {
            // For documents, the file should already be accessible
            return fileItem
        }
    }
    
    private func exportPhotoAsset(_ fileItem: FileItem) async -> FileItem? {
        // This is a simplified implementation
        // In a real app, you'd need to fetch the actual PHAsset and export it
        let fetchOptions = PHFetchOptions()
        fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        
        let assets = PHAsset.fetchAssets(with: .image, options: fetchOptions)
        
        // Find the matching asset (this is simplified - you'd want better matching)
        var targetAsset: PHAsset?
        assets.enumerateObjects { asset, _, stop in
            if asset.creationDate?.timeIntervalSince1970 == fileItem.createdDate.timeIntervalSince1970 {
                targetAsset = asset
                stop.pointee = true
            }
        }
        
        guard let asset = targetAsset else { return nil }
        
        return await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.isSynchronous = false
            options.deliveryMode = .highQualityFormat
            
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: PHImageManagerMaximumSize,
                contentMode: .aspectFit,
                options: options
            ) { image, _ in
                guard let image = image,
                      let data = image.jpegData(compressionQuality: 0.8) else {
                    continuation.resume(returning: nil)
                    return
                }
                
                let fileName = "IMG_\(Int(Date().timeIntervalSince1970)).jpg"
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
                
                do {
                    try data.write(to: tempURL)
                    
                    let actualFileItem = FileItem(
                        url: tempURL,
                        name: fileName,
                        size: Int64(data.count),
                        mimeType: "image/jpeg",
                        createdDate: fileItem.createdDate,
                        modifiedDate: fileItem.modifiedDate,
                        isDirectory: false
                    )
                    
                    continuation.resume(returning: actualFileItem)
                } catch {
                    print("❌ Error saving exported image: \(error)")
                    continuation.resume(returning: nil)
                }
            }
        }
    }
    
    private func exportVideoAsset(_ fileItem: FileItem) async -> FileItem? {
        // Similar implementation for video assets
        // This is simplified - you'd implement proper video export
        return fileItem
    }
    
    deinit {
        // Clean up observers and timer
        documentTimer?.invalidate()
        documentTimer = nil
        
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
        
        if let observer = photoLibraryObserver {
            NotificationCenter.default.removeObserver(observer)
            photoLibraryObserver = nil
        }
        if let observer = documentObserver {
            NotificationCenter.default.removeObserver(observer)
            documentObserver = nil
        }
    }
}

// MARK: - URL Extensions
extension URL {
    func mimeType() -> String? {
        guard let utType = UTType(filenameExtension: self.pathExtension) else {
            return nil
        }
        return utType.preferredMIMEType
    }
}
