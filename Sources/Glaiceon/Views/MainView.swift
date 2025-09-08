import SwiftUI
import PhotosUI

struct MainView: View {
    @StateObject private var authService = AuthService.shared
    @State private var selectedTab = 0
    
    var body: some View {
        TabView(selection: $selectedTab) {
            // Archive List Tab
            ArchiveListView()
                .tabItem {
                    Image(systemName: "archivebox")
                    Text("Archives")
                }
                .tag(0)
            
            // Upload Tab
            UploadView()
                .tabItem {
                    Image(systemName: "plus.circle")
                    Text("Upload")
                }
                .tag(1)
            
            // Billing Tab
            BillingView()
                .tabItem {
                    Image(systemName: "creditcard")
                    Text("Billing")
                }
                .tag(2)
            
            // Settings Tab
            SettingsView()
                .tabItem {
                    Image(systemName: "gear")
                    Text("Settings")
                }
                .tag(3)
        }
        .navigationBarHidden(true)
    }
}

// MARK: - Archive List View
struct ArchiveListView: View {
    @StateObject private var archiveService = ArchiveService.shared
    @StateObject private var authService = AuthService.shared
    
    @State private var searchText = ""
    @State private var selectedSortOption: SortOption = .uploadDate
    @State private var selectedSortOrder: SortOrder = .descending
    @State private var selectedStatus: ArchiveStatus? = nil
    @State private var showingSortOptions = false
    @State private var showingFilterOptions = false
    @State private var showingStats = false
    
    var filteredArchives: [ArchiveItem] {
        archiveService.filterArchives(by: selectedStatus, searchText: searchText)
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Search and Filter Bar
                VStack(spacing: 8) {
                    HStack {
                        // Search Bar
                        HStack {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.secondary)
                            
                            TextField("Search archives...", text: $searchText)
                                .textFieldStyle(PlainTextFieldStyle())
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(.systemGray6))
                        .cornerRadius(10)
                        
                        // Filter Button
                        Button(action: { showingFilterOptions = true }) {
                            Image(systemName: selectedStatus != nil ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                                .font(.title2)
                                .foregroundColor(selectedStatus != nil ? .blue : .secondary)
                        }
                        
                        // Sort Button
                        Button(action: { showingSortOptions = true }) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.title2)
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    // Stats Summary
                    if !archiveService.archives.isEmpty {
                        HStack {
                            Button(action: { showingStats = true }) {
                                HStack(spacing: 4) {
                                    Text("\(filteredArchives.count) items")
                                    Text("•")
                                    Text(archiveService.formattedTotalSize)
                                }
                                .font(.caption)
                                .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            if selectedStatus != nil {
                                Button("Clear Filter") {
                                    selectedStatus = nil
                                }
                                .font(.caption)
                                .foregroundColor(.blue)
                            }
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
                
                // Archive List
                if archiveService.isLoading && archiveService.archives.isEmpty {
                    VStack {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text("Loading archives...")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.top, 8)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if filteredArchives.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: searchText.isEmpty ? "archivebox" : "magnifyingglass")
                            .font(.system(size: 50))
                            .foregroundColor(.secondary)
                        
                        Text(searchText.isEmpty ? "No archives yet" : "No matching archives")
                            .font(.title2)
                            .fontWeight(.medium)
                        
                        Text(searchText.isEmpty ? "Upload your first file to get started" : "Try adjusting your search or filter")
                            .font(.body)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(filteredArchives) { archive in
                                ArchiveItemCard(
                                    archive: archive,
                                    onDelete: {
                                        Task {
                                            await archiveService.deleteArchive(archive.id)
                                        }
                                    },
                                    onRestore: {
                                        Task {
                                            await archiveService.restoreArchive(archive.id)
                                        }
                                    },
                                    onShare: {
                                        // TODO: Implement share functionality
                                    }
                                )
                            }
                            
                            // Load More Button
                            if archiveService.hasMorePages {
                                Button(action: {
                                    Task {
                                        await archiveService.loadMoreArchives()
                                    }
                                }) {
                                    HStack {
                                        if archiveService.isLoading {
                                            ProgressView()
                                                .scaleEffect(0.8)
                                        }
                                        Text("Load More")
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color(.systemGray6))
                                    .cornerRadius(10)
                                }
                                .disabled(archiveService.isLoading)
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 20)
                    }
                    .refreshable {
                        await archiveService.refreshArchives()
                    }
                }
            }
            .navigationTitle("Archives")
            .navigationBarTitleDisplayMode(.large)
            .onAppear {
                if archiveService.archives.isEmpty {
                    Task {
                        await archiveService.loadArchives()
                    }
                }
            }
            .alert("Error", isPresented: .constant(archiveService.errorMessage != nil)) {
                Button("OK") {
                    archiveService.clearError()
                }
            } message: {
                if let errorMessage = archiveService.errorMessage {
                    Text(errorMessage)
                }
            }
            .sheet(isPresented: $showingSortOptions) {
                SortOptionsView(
                    selectedSortOption: $selectedSortOption,
                    selectedSortOrder: $selectedSortOrder,
                    onApply: {
                        Task {
                            await archiveService.loadArchives(
                                sortBy: selectedSortOption,
                                sortOrder: selectedSortOrder,
                                refresh: true
                            )
                        }
                    }
                )
            }
            .sheet(isPresented: $showingFilterOptions) {
                FilterOptionsView(selectedStatus: $selectedStatus)
            }
            .sheet(isPresented: $showingStats) {
                StatsView(archiveService: archiveService)
            }
        }
    }
}

// MARK: - Upload View
struct UploadView: View {
    @StateObject private var uploadService = UploadService.shared
    @StateObject private var fileMonitor = FileMonitorService.shared
    
    @State private var showingDocumentPicker = false
    @State private var showingPhotoPicker = false
    @State private var showingCamera = false
    @State private var showingUploadDialog = false
    @State private var showingAutoUploadSettings = false
    
    @State private var selectedFiles: [FileItem] = []
    @State private var cameraFile: FileItem?
    @State private var fileToUpload: FileItem?
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // Upload Options
                VStack(spacing: 16) {
                    // Quick Upload Buttons
                    HStack(spacing: 16) {
                        UploadOptionButton(
                            icon: "camera.fill",
                            title: "Camera",
                            color: .blue
                        ) {
                            showingCamera = true
                        }
                        
                        UploadOptionButton(
                            icon: "photo.fill",
                            title: "Photos",
                            color: .green
                        ) {
                            showingPhotoPicker = true
                        }
                        
                        UploadOptionButton(
                            icon: "doc.fill",
                            title: "Files",
                            color: .orange
                        ) {
                            showingDocumentPicker = true
                        }
                    }
                    
                    // Auto Upload Status
                    AutoUploadStatusCard {
                        showingAutoUploadSettings = true
                    }
                }
                .padding(.horizontal)
                
                // Upload Queue
                if !uploadService.uploadQueue.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Upload Queue (\(uploadService.uploadQueue.count))")
                                .font(.headline)
                            
                            Spacer()
                            
                            if uploadService.isUploading {
                                Button("Pause") {
                                    uploadService.pauseUploads()
                                }
                                .font(.caption)
                            }
                            
                            Button("Clear Completed") {
                                uploadService.clearCompleted()
                            }
                            .font(.caption)
                        }
                        
                        if uploadService.isUploading {
                            ProgressView(value: uploadService.totalProgress)
                                .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                        }
                        
                        LazyVStack(spacing: 8) {
                            ForEach(uploadService.uploadQueue) { item in
                                UploadQueueItemView(item: item) {
                                    uploadService.removeFromQueue(item)
                                } onRetry: {
                                    uploadService.retryUpload(item)
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                } else {
                    Spacer()
                    
                    VStack(spacing: 16) {
                        Image(systemName: "tray.and.arrow.up.fill")
                            .font(.system(size: 60))
                            .foregroundColor(.secondary)
                        
                        Text("No files in upload queue")
                            .font(.title2)
                            .foregroundColor(.secondary)
                        
                        Text("Select files to start uploading")
                            .font(.body)
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                }
            }
            .navigationTitle("Upload")
            .sheet(isPresented: $showingDocumentPicker) {
                DocumentPickerView(selectedFiles: $selectedFiles)
                    .onDisappear {
                        if !selectedFiles.isEmpty {
                            if selectedFiles.count == 1 {
                                fileToUpload = selectedFiles.first
                                showingUploadDialog = true
                            } else {
                                uploadService.addMultipleToQueue(selectedFiles)
                            }
                            selectedFiles.removeAll()
                        }
                    }
            }
            .sheet(isPresented: $showingPhotoPicker) {
                PhotoPickerView(
                    selectedFiles: $selectedFiles,
                    selectionLimit: 0
                )
                .onDisappear {
                    if !selectedFiles.isEmpty {
                        if selectedFiles.count == 1 {
                            fileToUpload = selectedFiles.first
                            showingUploadDialog = true
                        } else {
                            uploadService.addMultipleToQueue(selectedFiles, category: "Photos")
                        }
                        selectedFiles.removeAll()
                    }
                }
            }
            .sheet(isPresented: $showingCamera) {
                CameraView(selectedFile: $cameraFile)
                    .onDisappear {
                        if let file = cameraFile {
                            fileToUpload = file
                            showingUploadDialog = true
                            cameraFile = nil
                        }
                    }
            }
            .sheet(isPresented: $showingAutoUploadSettings) {
                AutoUploadSettingsView()
            }
            .sheet(isPresented: $showingUploadDialog) {
                if let file = fileToUpload {
                    UploadDialogView(fileItem: file) { fileName, description, category in
                        uploadService.addToQueue(file, fileName: fileName, description: description, category: category)
                        fileToUpload = nil
                    }
                }
            }
        }
    }
}

// MARK: - Settings View
struct SettingsView: View {
    @StateObject private var authService = AuthService.shared
    @State private var showingSignOutAlert = false
    
    var body: some View {
        NavigationView {
            List {
                // User Info Section
                Section {
                    if let user = authService.currentUser {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(user.username)
                                .font(.headline)
                            Text(user.email)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            if user.emailVerified {
                                HStack {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                        .font(.caption)
                                    Text("Email verified")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("Account")
                }
                
                // App Settings Section
                Section {
                    NavigationLink(destination: Text("Notifications Settings")) {
                        Label("Notifications", systemImage: "bell")
                    }
                    
                    NavigationLink(destination: Text("Storage Settings")) {
                        Label("Storage", systemImage: "externaldrive")
                    }
                    
                    NavigationLink(destination: Text("Privacy Settings")) {
                        Label("Privacy", systemImage: "lock")
                    }
                } header: {
                    Text("Settings")
                }
                
                // Support Section
                Section {
                    NavigationLink(destination: Text("Help & Support")) {
                        Label("Help & Support", systemImage: "questionmark.circle")
                    }
                    
                    NavigationLink(destination: Text("About")) {
                        Label("About", systemImage: "info.circle")
                    }
                } header: {
                    Text("Support")
                }
                
                // Sign Out Section
                Section {
                    Button(action: {
                        showingSignOutAlert = true
                    }) {
                        Label("Sign Out", systemImage: "arrow.right.square")
                            .foregroundColor(.red)
                    }
                }
            }
            .navigationTitle("Settings")
            .alert("Sign Out", isPresented: $showingSignOutAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Sign Out", role: .destructive) {
                    authService.signOut()
                }
            } message: {
                Text("Are you sure you want to sign out?")
            }
        }
    }
}

struct MainView_Previews: PreviewProvider {
    static var previews: some View {
        MainView()
    }
}

// MARK: - Upload Option Button
struct UploadOptionButton: View {
    let icon: String
    let title: String
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 30))
                    .foregroundColor(color)
                
                Text(title)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundColor(.primary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 80)
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
    }
}

// MARK: - Auto Upload Status Card
struct AutoUploadStatusCard: View {
    @StateObject private var fileMonitor = FileMonitorService.shared
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "icloud.and.arrow.up")
                            .foregroundColor(fileMonitor.autoUploadSettings.isEnabled ? .green : .gray)
                        
                        Text("Auto Upload")
                            .font(.headline)
                            .foregroundColor(.primary)
                        
                        Spacer()
                        
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Text(fileMonitor.autoUploadSettings.isEnabled ? "Enabled" : "Disabled")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    if fileMonitor.isMonitoring && fileMonitor.autoUploadSettings.isEnabled {
                        Text("Monitoring for new files...")
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                }
                
                Spacer()
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Upload Queue Item View
struct UploadQueueItemView: View {
    let item: UploadQueueItem
    let onRemove: () -> Void
    let onRetry: () -> Void
    
    var body: some View {
        HStack {
            // File icon
            Image(systemName: fileIcon(for: item.fileItem))
                .font(.system(size: 24))
                .foregroundColor(fileIconColor(for: item.fileItem))
                .frame(width: 40, height: 40)
            
            // File info
            VStack(alignment: .leading, spacing: 2) {
                Text(item.fileName)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .lineLimit(1)
                
                Text(formatFileSize(item.fileItem.size))
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                if item.status == .uploading {
                    ProgressView(value: item.progress)
                        .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                        .frame(height: 4)
                }
            }
            
            Spacer()
            
            // Status indicator
            VStack {
                statusIcon
                
                if item.status == .failed {
                    Button("Retry") {
                        onRetry()
                    }
                    .font(.caption)
                    .foregroundColor(.blue)
                }
            }
            
            // Remove button
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.red)
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(8)
    }
    
    @ViewBuilder
    private var statusIcon: some View {
        switch item.status {
        case .waiting:
            Image(systemName: "clock")
                .foregroundColor(.orange)
        case .uploading:
            ProgressView()
                .scaleEffect(0.8)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.red)
        case .cancelled:
            Image(systemName: "xmark.circle")
                .foregroundColor(.gray)
        }
    }
    
    private func fileIcon(for fileItem: FileItem) -> String {
        if fileItem.isImage {
            return "photo"
        } else if fileItem.isVideo {
            return "video"
        } else if fileItem.isAudio {
            return "music.note"
        } else if fileItem.isDocument {
            return "doc.text"
        } else {
            return "doc"
        }
    }
    
    private func fileIconColor(for fileItem: FileItem) -> Color {
        if fileItem.isImage {
            return .blue
        } else if fileItem.isVideo {
            return .purple
        } else if fileItem.isAudio {
            return .green
        } else if fileItem.isDocument {
            return .orange
        } else {
            return .gray
        }
    }
    
    private func formatFileSize(_ size: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: size)
    }
}

// MARK: - Sort Options View
struct SortOptionsView: View {
    @Binding var selectedSortOption: SortOption
    @Binding var selectedSortOrder: SortOrder
    let onApply: () -> Void
    
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Sort by")
                        .font(.headline)
                    
                    ForEach(SortOption.allCases, id: \.self) { option in
                        Button(action: {
                            selectedSortOption = option
                        }) {
                            HStack {
                                Text(option.displayName)
                                    .foregroundColor(.primary)
                                Spacer()
                                if selectedSortOption == option {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(.blue)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
                
                VStack(alignment: .leading, spacing: 12) {
                    Text("Order")
                        .font(.headline)
                    
                    ForEach(SortOrder.allCases, id: \.self) { order in
                        Button(action: {
                            selectedSortOrder = order
                        }) {
                            HStack {
                                Text(order.displayName)
                                    .foregroundColor(.primary)
                                Spacer()
                                if selectedSortOrder == order {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(.blue)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
                
                Spacer()
                
                Button("Apply") {
                    onApply()
                    presentationMode.wrappedValue.dismiss()
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(10)
            }
            .padding()
            .navigationTitle("Sort Options")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("Cancel") {
                presentationMode.wrappedValue.dismiss()
            })
        }
    }
}

// MARK: - Filter Options View
struct FilterOptionsView: View {
    @Binding var selectedStatus: ArchiveStatus?
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Filter by Status")
                        .font(.headline)
                    
                    Button(action: {
                        selectedStatus = nil
                    }) {
                        HStack {
                            Text("All")
                                .foregroundColor(.primary)
                            Spacer()
                            if selectedStatus == nil {
                                Image(systemName: "checkmark")
                                    .foregroundColor(.blue)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    
                    ForEach(ArchiveStatus.allCases, id: \.self) { status in
                        Button(action: {
                            selectedStatus = status
                        }) {
                            HStack {
                                StatusBadge(status: status)
                                Spacer()
                                if selectedStatus == status {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(.blue)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
                
                Spacer()
            }
            .padding()
            .navigationTitle("Filter Options")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("Done") {
                presentationMode.wrappedValue.dismiss()
            })
        }
    }
}

// MARK: - Stats View
struct StatsView: View {
    let archiveService: ArchiveService
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // Total Stats
                VStack(spacing: 12) {
                    Text("Total Archives")
                        .font(.headline)
                    
                    HStack(spacing: 30) {
                        VStack {
                            Text("\(archiveService.totalCount)")
                                .font(.title)
                                .fontWeight(.bold)
                            Text("Files")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        
                        VStack {
                            Text(archiveService.formattedTotalSize)
                                .font(.title)
                                .fontWeight(.bold)
                            Text("Storage")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(12)
                
                // Status Breakdown
                VStack(alignment: .leading, spacing: 12) {
                    Text("By Status")
                        .font(.headline)
                    
                    ForEach(Array(archiveService.statusCounts.keys.sorted()), id: \.self) { statusKey in
                        if let count = archiveService.statusCounts[statusKey],
                           let status = ArchiveStatus(rawValue: statusKey.uppercased()) {
                            HStack {
                                StatusBadge(status: status)
                                Spacer()
                                Text("\(count)")
                                    .fontWeight(.medium)
                            }
                        }
                    }
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(12)
                
                // File Type Breakdown
                VStack(alignment: .leading, spacing: 12) {
                    Text("By Type")
                        .font(.headline)
                    
                    ForEach(Array(archiveService.archivesByType.keys.sorted()), id: \.self) { type in
                        if let count = archiveService.archivesByType[type] {
                            HStack {
                                Text(type)
                                Spacer()
                                Text("\(count)")
                                    .fontWeight(.medium)
                            }
                        }
                    }
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(12)
                
                Spacer()
            }
            .padding()
            .navigationTitle("Statistics")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("Done") {
                presentationMode.wrappedValue.dismiss()
            })
        }
    }
}
