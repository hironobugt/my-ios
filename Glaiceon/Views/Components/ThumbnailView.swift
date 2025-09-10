import SwiftUI

// MARK: - Thumbnail View
struct ThumbnailView: View {
    let archive: ArchiveItem
    let size: CGSize
    
    @State private var thumbnailImage: UIImage?
    @State private var isLoading = false
    
    init(archive: ArchiveItem, size: CGSize = CGSize(width: 60, height: 60)) {
        self.archive = archive
        self.size = size
    }
    
    var body: some View {
        Group {
            if let thumbnailImage = thumbnailImage {
                Image(uiImage: thumbnailImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .cornerRadius(8)
            } else if isLoading {
                ProgressView()
                    .frame(width: size.width, height: size.height)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(8)
            } else {
                fileTypeIcon
                    .frame(width: size.width, height: size.height)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(8)
            }
        }
        .onAppear {
            loadThumbnail()
        }
    }
    
    @ViewBuilder
    private var fileTypeIcon: some View {
        VStack {
            Image(systemName: systemImageName)
                .font(.system(size: size.width * 0.4))
                .foregroundColor(iconColor)
            
            if size.width > 40 {
                Text(fileExtension)
                    .font(.system(size: 8, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
    }
    
    private var systemImageName: String {
        if archive.isImageType {
            return "photo"
        } else if archive.isVideoType {
            return "video"
        } else if archive.isAudioType {
            return "music.note"
        } else if archive.isPDFType {
            return "doc.text"
        } else if archive.isDocumentType {
            return "doc"
        } else {
            return "doc.fill"
        }
    }
    
    private var iconColor: Color {
        if archive.isImageType {
            return .green
        } else if archive.isVideoType {
            return .blue
        } else if archive.isAudioType {
            return .purple
        } else if archive.isPDFType {
            return .red
        } else if archive.isDocumentType {
            return .orange
        } else {
            return .gray
        }
    }
    
    private var fileExtension: String {
        let components = archive.fileName.components(separatedBy: ".")
        return components.count > 1 ? components.last?.uppercased() ?? "" : ""
    }
    
    private func loadThumbnail() {
        guard archive.hasThumbnail else { 
            print("🖼️ No thumbnail available for \(archive.fileName)")
            return 
        }
        
        print("🖼️ Loading thumbnail for \(archive.fileName) (ID: \(archive.id))")
        isLoading = true
        
        Task {
            do {
                let thumbnailResponse = try await APIService.shared.getThumbnail(archiveId: archive.id)
                print("📄 Got thumbnail URL: \(thumbnailResponse.thumbnailUrl)")
                
                // Now load the actual image from the URL
                guard let imageURL = URL(string: thumbnailResponse.thumbnailUrl) else {
                    print("❌ Invalid thumbnail URL: \(thumbnailResponse.thumbnailUrl)")
                    await MainActor.run {
                        self.isLoading = false
                    }
                    return
                }
                
                let (imageData, _) = try await URLSession.shared.data(from: imageURL)
                
                await MainActor.run {
                    if let image = UIImage(data: imageData) {
                        print("✅ Successfully loaded thumbnail image for \(archive.fileName)")
                        self.thumbnailImage = image
                    } else {
                        print("❌ Failed to create UIImage from downloaded data for \(archive.fileName)")
                    }
                    self.isLoading = false
                }
            } catch {
                print("❌ Failed to load thumbnail for \(archive.fileName): \(error.localizedDescription)")
                await MainActor.run {
                    self.isLoading = false
                }
            }
        }
    }
}

// MARK: - Archive Item Card
struct ArchiveItemCard: View {
    let archive: ArchiveItem
    let onDelete: () -> Void
    let onRestore: () -> Void
    
    @StateObject private var downloadService = DownloadService.shared
    

    

    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                // Thumbnail
                ThumbnailView(archive: archive, size: CGSize(width: 60, height: 60))
                
                // File Info
                VStack(alignment: .leading, spacing: 4) {
                    Text(archive.fileName)
                        .font(.headline)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    
                    HStack {
                        StatusBadge(status: archive.archiveStatus)
                        Spacer()
                        Text(archive.formattedFileSize)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
                
                // Action Menu
                Menu {
                    if archive.archiveStatus == .archived {
                        Button(action: {
                            print("🔄 Restore action for \(archive.fileName)")
                            onRestore()
                        }) {
                            Label("Restore", systemImage: "arrow.clockwise")
                        }
                    }
                    
                    if archive.archiveStatus == .restored {
                        Button(action: {
                            print("📥 Download action for \(archive.fileName)")
                            Task {
                                do {
                                    try await DownloadService.shared.downloadFile(
                                        archiveId: archive.id,
                                        fileName: archive.fileName
                                    )
                                } catch {
                                    print("❌ Download failed: \(error.localizedDescription)")
                                }
                            }
                        }) {
                            Label("Download", systemImage: "arrow.down.circle")
                        }
                    }
                    
                    Button(role: .destructive, action: {
                        print("🗑️ Delete action for \(archive.fileName)")
                        onDelete()
                    }) {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.title2)
                        .foregroundColor(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .onTapGesture {
                    print("🔘 Menu tapped for \(archive.fileName) (status: \(archive.archiveStatus.rawValue))")
                }
            }
            .padding()
            
            // Progress bar for uploading/restoring/downloading status
            if archive.archiveStatus == .uploading || archive.archiveStatus == .restoring {
                ProgressView()
                    .progressViewStyle(LinearProgressViewStyle(tint: Color(archive.archiveStatus.color)))
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            } else if downloadService.isDownloading {
                VStack(spacing: 4) {
                    ProgressView(value: downloadService.downloadProgress)
                        .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                    
                    if let message = downloadService.downloadMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
        }
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)

    }
}

// MARK: - Status Badge
struct StatusBadge: View {
    let status: ArchiveStatus
    
    var body: some View {
        Text(status.displayName)
            .font(.caption2)
            .fontWeight(.medium)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(backgroundColor)
            .foregroundColor(textColor)
            .cornerRadius(12)
    }
    
    private var backgroundColor: Color {
        switch status {
        case .uploading: return .blue.opacity(0.2)
        case .archived: return .green.opacity(0.2)
        case .restoring: return .orange.opacity(0.2)
        case .restored: return .purple.opacity(0.2)
        case .failed: return .red.opacity(0.2)
        }
    }
    
    private var textColor: Color {
        switch status {
        case .uploading: return .blue
        case .archived: return .green
        case .restoring: return .orange
        case .restored: return .purple
        case .failed: return .red
        }
    }
}

// MARK: - Preview Providers
struct ThumbnailView_Previews: PreviewProvider {
    static var previews: some View {
        let sampleArchive = ArchiveItem(
            id: "1",
            fileName: "sample.jpg",
            fileSize: 1024000,
            uploadTimestamp: "2023-12-01T10:00:00Z",
            status: "ARCHIVED",
            storageClass: "GLACIER",
            metadata: [:],
            s3Key: "sample-key",
            fileType: "image/jpeg",
            hasThumbnail: true,
            thumbnailKey: "thumb-key",
            description: nil,
            category: nil
        )
        
        VStack {
            ThumbnailView(archive: sampleArchive)
            ArchiveItemCard(
                archive: sampleArchive,
                onDelete: {},
                onRestore: {}
            )
        }
        .padding()
    }
}
