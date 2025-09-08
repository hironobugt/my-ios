import Foundation
import UIKit
import Photos
import Combine

// MARK: - File Monitor Service
@MainActor
class FileMonitorService: NSObject, ObservableObject {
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
        
        isMonitoring = true
        setupPhotoLibraryMonitoring()
        setupDocumentMonitoring()
        
        // Initial scan
        Task {
            await scanForNewFiles()
        }
    }
    
    func stopMonitoring() {
        isMonitoring = false
        removeObservers()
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
        
        photoLibraryObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name(rawValue: "PHPhotoLibraryDidChangeNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task {
                await self?.checkForNewPhotos()
            }
        }
    }
    
    private func checkForNewPhotos() async {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized else { return }
        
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
            }
        }
    }
    
    private func createFileItem(from asset: PHAsset) -> FileItem? {
        let resources = PHAssetResource.assetResources(for: asset)
        guard let resource = resources.first else { return nil }
        
        let fileName = resource.originalFilename
        let mimeType = asset.mediaType == .image ? "image/jpeg" : "video/mp4"
        
        // Create a temporary URL (in real implementation, you'd get the actual file)
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        
        return FileItem(
            url: tempURL,
            name: fileName,
            size: Int64(resource.value(forKey: "fileSize") as? Int ?? 0),
            mimeType: mimeType,
            createdDate: asset.creationDate ?? Date(),
            modifiedDate: asset.modificationDate ?? Date(),
            isDirectory: false
        )
    }
    
    // MARK: - Document Monitoring
    private func setupDocumentMonitoring() {
        // Monitor common document directories
        let _ = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        let _ = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        
        // In a real implementation, you would use file system monitoring
        // For now, we'll use periodic checking
        Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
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
        if let observer = photoLibraryObserver {
            NotificationCenter.default.removeObserver(observer)
            photoLibraryObserver = nil
        }
        
        if let observer = documentObserver {
            NotificationCenter.default.removeObserver(observer)
            documentObserver = nil
        }
    }
    
    deinit {
        // Clean up observers - now safe since properties are nonisolated(unsafe)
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
