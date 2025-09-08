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
        guard archive.hasThumbnail else { return }
        
        isLoading = true
        
        Task {
            do {
                let imageData = try await APIService.shared.getThumbnail(archiveId: archive.id)
                
                await MainActor.run {
                    self.thumbnailImage = UIImage(data: imageData)
                    self.isLoading = false
                }
            } catch {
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
    let onShare: () -> Void
    
    @State private var showingActionSheet = false
    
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
                    
                    Text(archive.uploadDate, style: .relative)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                // Action Button
                Button(action: {
                    showingActionSheet = true
                }) {
                    Image(systemName: "ellipsis")
                        .font(.title2)
                        .foregroundColor(.secondary)
                }
            }
            .padding()
            
            // Progress bar for uploading/restoring status
            if archive.archiveStatus == .uploading || archive.archiveStatus == .restoring {
                ProgressView()
                    .progressViewStyle(LinearProgressViewStyle(tint: Color(archive.archiveStatus.color)))
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }
        }
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
        .confirmationDialog("Archive Actions", isPresented: $showingActionSheet) {
            if archive.archiveStatus == .archived {
                Button("Restore") {
                    onRestore()
                }
            }
            
            Button("Share") {
                onShare()
            }
            
            Button("Delete", role: .destructive) {
                onDelete()
            }
            
            Button("Cancel", role: .cancel) {}
        }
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
                onRestore: {},
                onShare: {}
            )
        }
        .padding()
    }
}
