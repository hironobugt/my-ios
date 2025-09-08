import Foundation
import UIKit
import Combine
import UniformTypeIdentifiers

// MARK: - Upload Service
@MainActor
class UploadService: ObservableObject {
    static let shared = UploadService()
    
    @Published var uploadQueue: [UploadQueueItem] = []
    @Published var isUploading = false
    @Published var totalProgress: Double = 0.0
    
    private let apiService = APIService.shared
    private let fileMonitor = FileMonitorService.shared
    private var cancellables = Set<AnyCancellable>()
    private var uploadTasks: [UUID: URLSessionUploadTask] = [:]
    
    private init() {
        setupAutoUpload()
    }
    
    // MARK: - Auto Upload Setup
    private func setupAutoUpload() {
        fileMonitor.$discoveredFiles
            .sink { [weak self] files in
                Task { @MainActor in
                    await self?.processDiscoveredFiles(files)
                }
            }
            .store(in: &cancellables)
    }
    
    private func processDiscoveredFiles(_ files: [FileItem]) async {
        guard fileMonitor.autoUploadSettings.isEnabled else { return }
        
        // Check if WiFi only is enabled
        if fileMonitor.autoUploadSettings.wifiOnly && !isConnectedToWiFi() {
            return
        }
        
        for file in files {
            // Check if file type is allowed
            guard isFileTypeAllowed(file) else { continue }
            
            // Check if file size is within limit
            guard file.size <= fileMonitor.autoUploadSettings.maxFileSize else { continue }
            
            // Check if file is already in queue
            guard !uploadQueue.contains(where: { $0.fileItem.url == file.url }) else { continue }
            
            let queueItem = UploadQueueItem(
                fileItem: file,
                category: fileMonitor.autoUploadSettings.autoCategory
            )
            
            uploadQueue.append(queueItem)
        }
        
        // Start uploading if not already uploading
        if !isUploading && !uploadQueue.isEmpty {
            await startUploading()
        }
    }
    
    // MARK: - Manual Upload
    func addToQueue(_ fileItem: FileItem, fileName: String? = nil, description: String? = nil, category: String? = nil) {
        let queueItem = UploadQueueItem(
            fileItem: fileItem,
            fileName: fileName,
            description: description,
            category: category
        )
        
        uploadQueue.append(queueItem)
        
        if !isUploading {
            Task {
                await startUploading()
            }
        }
    }
    
    func addMultipleToQueue(_ fileItems: [FileItem], category: String? = nil) {
        for fileItem in fileItems {
            let queueItem = UploadQueueItem(
                fileItem: fileItem,
                category: category
            )
            uploadQueue.append(queueItem)
        }
        
        if !isUploading {
            Task {
                await startUploading()
            }
        }
    }
    
    // MARK: - Upload Management
    func startUploading() async {
        guard !isUploading else { return }
        guard let nextItem = uploadQueue.first(where: { $0.status == .waiting }) else { return }
        
        isUploading = true
        
        // Update item status
        if let index = uploadQueue.firstIndex(where: { $0.id == nextItem.id }) {
            uploadQueue[index].status = .uploading
        }
        
        do {
            try await uploadFile(nextItem)
            
            // Mark as completed
            if let index = uploadQueue.firstIndex(where: { $0.id == nextItem.id }) {
                uploadQueue[index].status = .completed
                uploadQueue[index].progress = 1.0
            }
            
        } catch {
            // Mark as failed
            if let index = uploadQueue.firstIndex(where: { $0.id == nextItem.id }) {
                uploadQueue[index].status = .failed
                uploadQueue[index].error = error.localizedDescription
            }
        }
        
        // Continue with next item
        isUploading = false
        updateTotalProgress()
        
        // Process next item if available
        if uploadQueue.contains(where: { $0.status == .waiting }) {
            await startUploading()
        }
    }
    
    private func uploadFile(_ item: UploadQueueItem) async throws {
        // Read file data
        let fileData = try Data(contentsOf: item.fileItem.url)
        
        let uploadRequest = UploadRequest(
            fileData: fileData,
            fileName: item.fileName,
            description: item.description,
            category: item.category,
            mimeType: item.fileItem.mimeType,
            fileSize: item.fileItem.size
        )
        
        // Get upload URL or upload directly
        let response: UploadResponse = try await apiService.uploadFile(uploadRequest) { progress in
            Task { @MainActor in
                if let index = self.uploadQueue.firstIndex(where: { $0.id == item.id }) {
                    self.uploadQueue[index].progress = progress
                    self.updateTotalProgress()
                }
            }
        }
        
        print("Upload completed: \(response.message)")
    }
    
    // MARK: - Queue Management
    func removeFromQueue(_ item: UploadQueueItem) {
        // Cancel upload task if active
        if let task = uploadTasks[item.id] {
            task.cancel()
            uploadTasks.removeValue(forKey: item.id)
        }
        
        uploadQueue.removeAll { $0.id == item.id }
        updateTotalProgress()
    }
    
    func retryUpload(_ item: UploadQueueItem) {
        if let index = uploadQueue.firstIndex(where: { $0.id == item.id }) {
            uploadQueue[index].status = .waiting
            uploadQueue[index].progress = 0.0
            uploadQueue[index].error = nil
        }
        
        if !isUploading {
            Task {
                await startUploading()
            }
        }
    }
    
    func clearCompleted() {
        uploadQueue.removeAll { $0.status == .completed }
    }
    
    func pauseUploads() {
        // Cancel all active upload tasks
        for (_, task) in uploadTasks {
            task.cancel()
        }
        uploadTasks.removeAll()
        
        // Reset uploading items to waiting
        for index in uploadQueue.indices {
            if uploadQueue[index].status == .uploading {
                uploadQueue[index].status = .waiting
                uploadQueue[index].progress = 0.0
            }
        }
        
        isUploading = false
    }
    
    // MARK: - Helper Methods
    private func isFileTypeAllowed(_ file: FileItem) -> Bool {
        guard let utType = file.utType else { return false }
        
        for allowedType in fileMonitor.autoUploadSettings.allowedFileTypes {
            if let allowedUTType = UTType(allowedType),
               utType.conforms(to: allowedUTType) {
                return true
            }
        }
        
        return false
    }
    
    private func isConnectedToWiFi() -> Bool {
        // Simplified WiFi check - in real implementation, use Network framework
        return true // Placeholder
    }
    
    private func updateTotalProgress() {
        guard !uploadQueue.isEmpty else {
            totalProgress = 0.0
            return
        }
        
        let totalProgress = uploadQueue.reduce(0.0) { $0 + $1.progress }
        self.totalProgress = totalProgress / Double(uploadQueue.count)
    }
}

// MARK: - APIService Upload Extension
extension APIService {
    func uploadFile(_ request: UploadRequest, progressHandler: @escaping (Double) -> Void) async throws -> UploadResponse {
        // This is a simplified implementation
        // In a real app, you would:
        // 1. Get presigned URL from backend
        // 2. Upload file to S3 or similar
        // 3. Report progress through progressHandler
        // 4. Return response
        
        // Simulate upload progress
        for i in 0...10 {
            try await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
            await MainActor.run {
                progressHandler(Double(i) / 10.0)
            }
        }
        
        return UploadResponse(
            message: "File uploaded successfully",
            archiveId: UUID().uuidString,
            fileName: request.fileName,
            uploadUrl: nil
        )
    }
}
