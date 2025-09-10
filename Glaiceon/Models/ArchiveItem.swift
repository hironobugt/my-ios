import Foundation

// MARK: - Archive Models
struct ArchiveItem: Codable, Identifiable {
    let id: String
    let fileName: String
    let fileSize: Int64
    let uploadTimestamp: String
    let status: String
    let storageClass: String?
    let metadata: [String: String]
    let s3Key: String?
    let fileType: String
    let hasThumbnail: Bool
    let thumbnailKey: String?
    let description: String?
    let category: String?
    
    enum CodingKeys: String, CodingKey {
        case id = "archiveId"
        case fileName, fileSize, uploadTimestamp, status, storageClass
        case metadata, s3Key, fileType, hasThumbnail, thumbnailKey
        case description, category
    }
    
    // Computed properties
    var archiveStatus: ArchiveStatus {
        return ArchiveStatus(rawValue: status.uppercased()) ?? .archived
    }
    
    var uploadDate: Date {
        let formatter = ISO8601DateFormatter()
        return formatter.date(from: uploadTimestamp) ?? Date()
    }
    
    var formattedFileSize: String {
        return ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
    
    var isImageType: Bool {
        return fileType.lowercased().contains("image") || 
               fileName.lowercased().hasSuffix(".jpg") ||
               fileName.lowercased().hasSuffix(".jpeg") ||
               fileName.lowercased().hasSuffix(".png") ||
               fileName.lowercased().hasSuffix(".gif") ||
               fileName.lowercased().hasSuffix(".webp")
    }
    
    var isVideoType: Bool {
        return fileType.lowercased().contains("video") ||
               fileName.lowercased().hasSuffix(".mp4") ||
               fileName.lowercased().hasSuffix(".mov") ||
               fileName.lowercased().hasSuffix(".avi") ||
               fileName.lowercased().hasSuffix(".mkv")
    }
    
    var isAudioType: Bool {
        return fileType.lowercased().contains("audio") ||
               fileName.lowercased().hasSuffix(".mp3") ||
               fileName.lowercased().hasSuffix(".wav") ||
               fileName.lowercased().hasSuffix(".aac") ||
               fileName.lowercased().hasSuffix(".m4a")
    }
    
    var isPDFType: Bool {
        return fileType.lowercased().contains("pdf") ||
               fileName.lowercased().hasSuffix(".pdf")
    }
    
    var isDocumentType: Bool {
        return fileName.lowercased().hasSuffix(".doc") ||
               fileName.lowercased().hasSuffix(".docx") ||
               fileName.lowercased().hasSuffix(".txt") ||
               fileName.lowercased().hasSuffix(".rtf")
    }
}

enum ArchiveStatus: String, CaseIterable {
    case uploading = "UPLOADING"
    case archived = "ARCHIVED"
    case restoring = "RESTORING"
    case restored = "RESTORED"
    case failed = "FAILED"
    
    var displayName: String {
        switch self {
        case .uploading: return "Uploading"
        case .archived: return "Archived"
        case .restoring: return "Restoring"
        case .restored: return "Restored"
        case .failed: return "Failed"
        }
    }
    
    var color: String {
        switch self {
        case .uploading: return "blue"
        case .archived: return "green"
        case .restoring: return "orange"
        case .restored: return "purple"
        case .failed: return "red"
        }
    }
}

// MARK: - API Response Models
struct ArchiveListResponse: Codable {
    let archives: [ArchiveItem]
    let count: Int
    let totalSize: Int64
    let statusCounts: [String: Int]
    let pagination: PaginationInfo
    let user: UserInfo
}

struct PaginationInfo: Codable {
    let hasMore: Bool
    let lastEvaluatedKey: String?
}

struct UserInfo: Codable {
    let userId: String
    let username: String
    let email: String
}

struct ThumbnailResponse: Codable {
    let thumbnailUrl: String
    let fileType: String
    let cacheInfo: CacheInfo?
}

struct CacheInfo: Codable {
    let maxAge: Int64
}

struct StatusCounts: Codable {
    let uploading: Int
    let archived: Int
    let restoring: Int
    let restored: Int
    let failed: Int
}

// MARK: - Sort Options
enum SortOption: String, CaseIterable {
    case uploadDate = "uploadTimestamp"
    case fileName = "fileName"
    case fileSize = "fileSize"
    case status = "status"
    
    var displayName: String {
        switch self {
        case .uploadDate: return "Upload Date"
        case .fileName: return "Name"
        case .fileSize: return "Size"
        case .status: return "Status"
        }
    }
}

enum SortOrder: String, CaseIterable {
    case ascending = "asc"
    case descending = "desc"
    
    var displayName: String {
        switch self {
        case .ascending: return "Ascending"
        case .descending: return "Descending"
        }
    }
}
