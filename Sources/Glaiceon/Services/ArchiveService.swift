import Foundation

// MARK: - Archive Service
@MainActor
class ArchiveService: ObservableObject {
    static let shared = ArchiveService()
    
    @Published var archives: [ArchiveItem] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var hasMorePages = false
    @Published var totalCount = 0
    @Published var totalSize: Int64 = 0
    @Published var statusCounts: [String: Int] = [:]
    
    private let apiService = APIService.shared
    private var lastEvaluatedKey: String?
    private var currentSortBy: SortOption = .uploadDate
    private var currentSortOrder: SortOrder = .descending
    private let itemsPerPage = 20
    
    private init() {}
    
    // MARK: - Public Methods
    func loadArchives(sortBy: SortOption = .uploadDate, sortOrder: SortOrder = .descending, refresh: Bool = false) async {
        if refresh {
            archives = []
            lastEvaluatedKey = nil
            hasMorePages = false
        }
        
        currentSortBy = sortBy
        currentSortOrder = sortOrder
        
        isLoading = true
        errorMessage = nil
        
        do {
            let response = try await apiService.getArchives(
                limit: itemsPerPage,
                lastEvaluatedKey: lastEvaluatedKey,
                sortBy: sortBy.rawValue,
                sortOrder: sortOrder.rawValue
            )
            
            if refresh {
                archives = response.archives
            } else {
                archives.append(contentsOf: response.archives)
            }
            
            totalCount = response.count
            totalSize = response.totalSize
            statusCounts = response.statusCounts
            hasMorePages = response.pagination.hasMore
            lastEvaluatedKey = response.pagination.lastEvaluatedKey
            
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func loadMoreArchives() async {
        guard hasMorePages && !isLoading else { return }
        await loadArchives(sortBy: currentSortBy, sortOrder: currentSortOrder, refresh: false)
    }
    
    func refreshArchives() async {
        await loadArchives(sortBy: currentSortBy, sortOrder: currentSortOrder, refresh: true)
    }
    
    func deleteArchive(_ archiveId: String) async {
        isLoading = true
        errorMessage = nil
        
        do {
            try await apiService.deleteArchive(archiveId: archiveId)
            
            // Remove from local list
            archives.removeAll { $0.id == archiveId }
            totalCount = max(0, totalCount - 1)
            
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func restoreArchive(_ archiveId: String) async {
        isLoading = true
        errorMessage = nil
        
        do {
            try await apiService.restoreArchive(archiveId: archiveId)
            
            // Update status in local list
            if let index = archives.firstIndex(where: { $0.id == archiveId }) {
                let updatedArchive = archives[index]
                // Create a new instance with updated status
                // Note: Since ArchiveItem is a struct, we need to create a new instance
                archives[index] = ArchiveItem(
                    id: updatedArchive.id,
                    fileName: updatedArchive.fileName,
                    fileSize: updatedArchive.fileSize,
                    uploadTimestamp: updatedArchive.uploadTimestamp,
                    status: ArchiveStatus.restoring.rawValue,
                    storageClass: updatedArchive.storageClass,
                    metadata: updatedArchive.metadata,
                    s3Key: updatedArchive.s3Key,
                    fileType: updatedArchive.fileType,
                    hasThumbnail: updatedArchive.hasThumbnail,
                    thumbnailKey: updatedArchive.thumbnailKey,
                    description: updatedArchive.description,
                    category: updatedArchive.category
                )
            }
            
        } catch {
            errorMessage = error.localizedDescription
        }
        
        isLoading = false
    }
    
    func getThumbnailURL(for archive: ArchiveItem) -> URL? {
        guard archive.hasThumbnail,
              let thumbnailKey = archive.thumbnailKey else {
            return nil
        }
        
        // TODO: バックエンドAPIにサムネイルURL取得エンドポイントを追加する
        // 現在は仮のURL構造を使用
        let baseURL = "https://your-api-endpoint.com"
        return URL(string: "\(baseURL)/thumbnail/\(thumbnailKey)")
    }
    
    func clearError() {
        errorMessage = nil
    }
    
    // MARK: - Filter and Search
    func filterArchives(by status: ArchiveStatus? = nil, searchText: String = "") -> [ArchiveItem] {
        var filtered = archives
        
        // Filter by status
        if let status = status {
            filtered = filtered.filter { $0.archiveStatus == status }
        }
        
        // Filter by search text
        if !searchText.isEmpty {
            filtered = filtered.filter { archive in
                archive.fileName.localizedCaseInsensitiveContains(searchText) ||
                (archive.description?.localizedCaseInsensitiveContains(searchText) ?? false) ||
                (archive.category?.localizedCaseInsensitiveContains(searchText) ?? false)
            }
        }
        
        return filtered
    }
    
    // MARK: - Statistics
    var archivesByType: [String: Int] {
        var counts: [String: Int] = [:]
        
        for archive in archives {
            let type: String
            if archive.isImageType {
                type = "Images"
            } else if archive.isVideoType {
                type = "Videos"
            } else if archive.isAudioType {
                type = "Audio"
            } else if archive.isPDFType {
                type = "PDFs"
            } else if archive.isDocumentType {
                type = "Documents"
            } else {
                type = "Other"
            }
            
            counts[type, default: 0] += 1
        }
        
        return counts
    }
    
    var formattedTotalSize: String {
        return ByteCountFormatter.string(fromByteCount: totalSize, countStyle: .file)
    }
}
