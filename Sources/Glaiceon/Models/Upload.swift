import Foundation
import UIKit
import UniformTypeIdentifiers

// MARK: - Upload Models
struct UploadRequest {
    let fileData: Data
    let fileName: String
    let description: String?
    let category: String?
    let mimeType: String
    let fileSize: Int64
}

struct UploadResponse: Codable {
    let message: String
    let archiveId: String?
    let fileName: String?
    let uploadUrl: String?
}

struct UploadProgress {
    let fileName: String
    let progress: Double
    let status: UploadStatus
    let error: String?
}

enum UploadStatus {
    case waiting
    case uploading
    case completed
    case failed
    case cancelled
}

// MARK: - Auto Upload Settings
struct AutoUploadSettings: Codable {
    var isEnabled: Bool = false
    var wifiOnly: Bool = true
    var autoCategory: String = "Auto Upload"
    var maxFileSize: Int64 = 100 * 1024 * 1024 // 100MB
    var allowedFileTypes: Set<String> = ["public.image", "public.movie", "public.audio", "public.text"]
    var monitoredFolders: [String] = []
    
    static let `default` = AutoUploadSettings()
}

// MARK: - File Item for Upload
struct FileItem: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let name: String
    let size: Int64
    let mimeType: String
    let createdDate: Date
    let modifiedDate: Date
    let isDirectory: Bool
    
    var fileExtension: String {
        url.pathExtension.lowercased()
    }
    
    var utType: UTType? {
        UTType(filenameExtension: fileExtension)
    }
    
    var isImage: Bool {
        utType?.conforms(to: .image) ?? false
    }
    
    var isVideo: Bool {
        utType?.conforms(to: .movie) ?? false
    }
    
    var isAudio: Bool {
        utType?.conforms(to: .audio) ?? false
    }
    
    var isDocument: Bool {
        utType?.conforms(to: .text) ?? utType?.conforms(to: .pdf) ?? false
    }
}

// MARK: - Upload Queue Item
struct UploadQueueItem: Identifiable {
    let id = UUID()
    let fileItem: FileItem
    var fileName: String
    var description: String?
    var category: String?
    var status: UploadStatus = .waiting
    var progress: Double = 0.0
    var error: String?
    var createdAt: Date = Date()
    
    init(fileItem: FileItem, fileName: String? = nil, description: String? = nil, category: String? = nil) {
        self.fileItem = fileItem
        self.fileName = fileName ?? fileItem.name
        self.description = description
        self.category = category
    }
}
