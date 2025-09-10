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
            
            // Refresh archive list to show the new upload
            Task {
                await ArchiveService.shared.refreshArchives()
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
        
        // Convert to Base64
        let base64Content = fileData.base64EncodedString()
        
        // Create metadata
        var metadata: [String: String] = [:]
        metadata["uploadedFrom"] = "ios-app"  // Androidと同様のメタデータを追加
        if let description = item.description {
            metadata["description"] = description
        }
        if let category = item.category {
            metadata["category"] = category
        }
        metadata["mimeType"] = item.fileItem.mimeType
        metadata["fileSize"] = String(item.fileItem.size)
        
        // Validate fileName
        let finalFileName = item.fileName.isEmpty ? item.fileItem.name : item.fileName
        
        let uploadRequest = UploadRequest(
            fileName: finalFileName,
            fileContent: base64Content,
            metadata: metadata
        )
        
        // Debug log
        print("📤 Upload Request:")
        print("  - fileName: '\(uploadRequest.fileName)' (length: \(uploadRequest.fileName.count))")
        print("  - fileContent length: \(uploadRequest.fileContent.count)")
        print("  - metadata: \(uploadRequest.metadata)")
        print("  - original file name: '\(item.fileItem.name)'")
        
        // Test JSON encoding to see the actual field names (camelCase)
        do {
            let encoder = JSONEncoder()
            // Don't set keyEncodingStrategy to keep camelCase
            let jsonData = try encoder.encode(uploadRequest)
            if let jsonString = String(data: jsonData, encoding: .utf8) {
                let preview = String(jsonString.prefix(200)) + (jsonString.count > 200 ? "..." : "")
                print("📄 JSON Preview (camelCase): \(preview)")
            }
        } catch {
            print("❌ JSON encoding test failed: \(error)")
        }
        
        // Validate required fields
        guard !uploadRequest.fileName.isEmpty else {
            throw NSError(domain: "UploadError", code: 400, userInfo: [NSLocalizedDescriptionKey: "fileName is empty"])
        }
        guard !uploadRequest.fileContent.isEmpty else {
            throw NSError(domain: "UploadError", code: 400, userInfo: [NSLocalizedDescriptionKey: "fileContent is empty"])
        }
        
        // Upload file
        let response: UploadResponse = try await apiService.uploadFile(uploadRequest) { progress in
            Task { @MainActor in
                if let index = self.uploadQueue.firstIndex(where: { $0.id == item.id }) {
                    self.uploadQueue[index].progress = progress
                    self.updateTotalProgress()
                }
            }
        }
        
        print("✅ Upload completed: \(response.message)")
        print("📄 Archive ID: \(response.archiveId ?? "N/A")")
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
        // Report initial progress
        await MainActor.run {
            progressHandler(0.1)
        }
        
        // Create a custom request for upload with camelCase encoding
        guard let url = URL(string: APIConfig.baseURL + "/archive/upload") else {
            throw NetworkError.invalidURL
        }
        
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Add authorization header
        if let token = await AuthService.shared.getStoredToken() {
            urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        // Use camelCase encoder for upload
        let camelCaseEncoder = JSONEncoder()
        // Don't set keyEncodingStrategy to keep camelCase
        
        do {
            let bodyData = try camelCaseEncoder.encode(request)
            urlRequest.httpBody = bodyData
            
            // Log the request for debugging
            if let bodyString = String(data: bodyData, encoding: .utf8) {
                let preview = String(bodyString.prefix(200)) + (bodyString.count > 200 ? "..." : "")
                print("📤 Upload JSON (camelCase): \(preview)")
            }
            
            let (data, response) = try await URLSession.shared.data(for: urlRequest)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw NetworkError.networkFailure
            }
            
            if httpResponse.statusCode == 401 {
                throw NetworkError.unauthorized
            }
            
            if httpResponse.statusCode >= 400 {
                if let errorString = String(data: data, encoding: .utf8) {
                    print("❌ Upload error response: \(errorString)")
                    throw NetworkError.serverError(errorString)
                } else {
                    throw NetworkError.serverError("Upload failed with status \(httpResponse.statusCode)")
                }
            }
            
            // Decode response with snake_case decoder
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            let uploadResponse = try decoder.decode(UploadResponse.self, from: data)
            
            // Report completion
            await MainActor.run {
                progressHandler(1.0)
            }
            
            return uploadResponse
            
        } catch {
            if error is NetworkError {
                throw error
            } else {
                throw NetworkError.networkFailure
            }
        }
    }
}
