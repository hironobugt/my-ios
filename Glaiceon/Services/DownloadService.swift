import Foundation
import UIKit
import Photos

// MARK: - Download Service
@MainActor
class DownloadService: ObservableObject {
    static let shared = DownloadService()
    
    @Published var isDownloading = false
    @Published var downloadProgress: Double = 0.0
    @Published var downloadMessage: String?
    
    private let apiService = APIService.shared
    
    private init() {}
    
    // MARK: - Download Methods
    func downloadFile(archiveId: String, fileName: String) async throws {
        isDownloading = true
        downloadProgress = 0.0
        downloadMessage = "Preparing download..."
        
        do {
            // Get download response from API
            let downloadResponse = try await apiService.downloadFile(archiveId: archiveId)
            
            downloadProgress = 0.5
            downloadMessage = "Processing file..."
            
            switch downloadResponse.status {
            case "success":
                if let content = downloadResponse.content,
                   let fileName = downloadResponse.fileName ?? fileName {
                    try await saveFileContent(content: content, fileName: fileName, contentType: downloadResponse.contentType)
                    downloadMessage = "File downloaded successfully: \(fileName)"
                } else if let downloadUrl = downloadResponse.downloadUrl {
                    try await downloadFromUrl(url: downloadUrl, fileName: fileName)
                    downloadMessage = "File downloaded successfully: \(fileName)"
                } else {
                    throw DownloadError.noContent
                }
                
            case "ready":
                downloadMessage = "File is ready for download"
                
            case "not_ready":
                throw DownloadError.notReady
                
            default:
                throw DownloadError.unknownStatus(downloadResponse.status)
            }
            
            downloadProgress = 1.0
            
        } catch {
            downloadMessage = "Download failed: \(error.localizedDescription)"
            throw error
        } finally {
            // Reset after 3 seconds
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                self.isDownloading = false
                self.downloadProgress = 0.0
                self.downloadMessage = nil
            }
        }
    }
    
    // MARK: - Private Methods
    private func saveFileContent(content: String, fileName: String, contentType: String?) async throws {
        guard let data = Data(base64Encoded: content) else {
            throw DownloadError.invalidContent
        }
        
        // Determine if it's an image/video that should be saved to Photos
        if let contentType = contentType {
            if contentType.starts(with: "image/") {
                try await saveImageToPhotos(data: data, fileName: fileName)
                return
            } else if contentType.starts(with: "video/") {
                try await saveVideoToPhotos(data: data, fileName: fileName)
                return
            }
        }
        
        // For other files, save to Documents directory
        try saveToDocuments(data: data, fileName: fileName)
    }
    
    private func downloadFromUrl(url: String, fileName: String) async throws {
        guard let downloadUrl = URL(string: url) else {
            throw DownloadError.invalidUrl
        }
        
        let (data, _) = try await URLSession.shared.data(from: downloadUrl)
        
        // Try to determine content type from file extension
        let contentType = mimeType(for: fileName)
        
        if contentType.starts(with: "image/") {
            try await saveImageToPhotos(data: data, fileName: fileName)
        } else if contentType.starts(with: "video/") {
            try await saveVideoToPhotos(data: data, fileName: fileName)
        } else {
            try saveToDocuments(data: data, fileName: fileName)
        }
    }
    
    private func saveImageToPhotos(data: Data, fileName: String) async throws {
        guard let image = UIImage(data: data) else {
            throw DownloadError.invalidImageData
        }
        
        return try await withCheckedThrowingContinuation { continuation in
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                guard status == .authorized else {
                    continuation.resume(throwing: DownloadError.photoLibraryPermissionDenied)
                    return
                }
                
                PHPhotoLibrary.shared().performChanges({
                    PHAssetCreationRequest.creationRequestForAsset(from: image)
                }) { success, error in
                    if success {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: error ?? DownloadError.photoSaveFailed)
                    }
                }
            }
        }
    }
    
    private func saveVideoToPhotos(data: Data, fileName: String) async throws {
        // Save to temporary file first
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try data.write(to: tempURL)
        
        return try await withCheckedThrowingContinuation { continuation in
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                guard status == .authorized else {
                    continuation.resume(throwing: DownloadError.photoLibraryPermissionDenied)
                    return
                }
                
                PHPhotoLibrary.shared().performChanges({
                    PHAssetCreationRequest.creationRequestForAssetFromVideo(atFileURL: tempURL)
                }) { success, error in
                    // Clean up temp file
                    try? FileManager.default.removeItem(at: tempURL)
                    
                    if success {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: error ?? DownloadError.videoSaveFailed)
                    }
                }
            }
        }
    }
    
    private func saveToDocuments(data: Data, fileName: String) throws {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fileURL = documentsPath.appendingPathComponent(fileName)
        
        try data.write(to: fileURL)
        print("📁 File saved to Documents: \(fileURL.path)")
    }
    
    private func mimeType(for fileName: String) -> String {
        let pathExtension = (fileName as NSString).pathExtension.lowercased()
        
        switch pathExtension {
        case "jpg", "jpeg":
            return "image/jpeg"
        case "png":
            return "image/png"
        case "gif":
            return "image/gif"
        case "mp4":
            return "video/mp4"
        case "mov":
            return "video/quicktime"
        case "pdf":
            return "application/pdf"
        case "txt":
            return "text/plain"
        case "doc":
            return "application/msword"
        case "docx":
            return "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        default:
            return "application/octet-stream"
        }
    }
}

// MARK: - Download Errors
enum DownloadError: LocalizedError {
    case noContent
    case notReady
    case unknownStatus(String)
    case invalidContent
    case invalidUrl
    case invalidImageData
    case photoLibraryPermissionDenied
    case photoSaveFailed
    case videoSaveFailed
    
    var errorDescription: String? {
        switch self {
        case .noContent:
            return "No file content available for download"
        case .notReady:
            return "File is not ready for download yet. Please wait for restoration to complete."
        case .unknownStatus(let status):
            return "Unknown download status: \(status)"
        case .invalidContent:
            return "Invalid file content received"
        case .invalidUrl:
            return "Invalid download URL"
        case .invalidImageData:
            return "Invalid image data"
        case .photoLibraryPermissionDenied:
            return "Photo library access denied. Please enable in Settings."
        case .photoSaveFailed:
            return "Failed to save photo to library"
        case .videoSaveFailed:
            return "Failed to save video to library"
        }
    }
}