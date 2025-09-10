import SwiftUI
import PhotosUI
import Photos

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
    
    @State private var showingStats = false
    
    var filteredArchives: [ArchiveItem] {
        archiveService.archives
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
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
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                }
                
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
                        Image(systemName: "archivebox")
                            .font(.system(size: 50))
                            .foregroundColor(.secondary)
                        
                        Text("No archives yet")
                            .font(.title2)
                            .fontWeight(.medium)
                        
                        Text("Upload your first file to get started")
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
    @State private var showingPermissionAlert = false
    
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
                            requestPhotoLibraryPermission()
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
                
                Spacer()
                
                // Simple upload status
                if uploadService.isUploading {
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.2)
                        
                        Text("Uploading files...")
                            .font(.headline)
                            .foregroundColor(.primary)
                        
                        Text("Files are being uploaded in the background")
                            .font(.body)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                } else {
                    VStack(spacing: 16) {
                        Image(systemName: "tray.and.arrow.up.fill")
                            .font(.system(size: 60))
                            .foregroundColor(.secondary)
                        
                        Text("Ready to upload")
                            .font(.title2)
                            .foregroundColor(.secondary)
                        
                        Text("Select files to start uploading")
                            .font(.body)
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
            }
            .navigationTitle("Upload")
            .sheet(isPresented: $showingDocumentPicker) {
                DocumentPickerView(selectedFiles: $selectedFiles)
            }
            .sheet(isPresented: $showingPhotoPicker) {
                PhotoPickerView(
                    selectedFiles: $selectedFiles,
                    selectionLimit: 0
                )
            }
            .onChange(of: selectedFiles) { _, newFiles in
                if !newFiles.isEmpty && !showingPhotoPicker && !showingDocumentPicker {
                    if newFiles.count == 1 {
                        fileToUpload = newFiles.first
                        // Add a small delay to ensure the picker is fully dismissed
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            showingUploadDialog = true
                        }
                    } else {
                        let category = showingPhotoPicker ? "Photos" : nil
                        uploadService.addMultipleToQueue(newFiles, category: category)
                    }
                    selectedFiles.removeAll()
                }
            }
            .sheet(isPresented: $showingCamera) {
                CameraView(selectedFile: $cameraFile)
            }
            .onChange(of: cameraFile) { _, newFile in
                if let file = newFile, !showingCamera {
                    fileToUpload = file
                    // Add a small delay to ensure the camera is fully dismissed
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        showingUploadDialog = true
                    }
                    cameraFile = nil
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
            .alert("Photo Access Required", isPresented: $showingPermissionAlert) {
                Button("Settings") {
                    if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(settingsUrl)
                    }
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("Please allow access to your photo library in Settings to select photos for upload.")
            }
        }
    }
    
    // MARK: - Permission Handling
    private func requestPhotoLibraryPermission() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        
        switch status {
        case .authorized, .limited:
            DispatchQueue.main.async {
                showingPhotoPicker = true
            }
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { newStatus in
                DispatchQueue.main.async {
                    switch newStatus {
                    case .authorized, .limited:
                        showingPhotoPicker = true
                    case .denied, .restricted:
                        showingPermissionAlert = true
                    default:
                        showingPermissionAlert = true
                    }
                }
            }
        case .denied, .restricted:
            DispatchQueue.main.async {
                showingPermissionAlert = true
            }
        @unknown default:
            DispatchQueue.main.async {
                showingPermissionAlert = true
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
                    
                    #if DEBUG
                    NavigationLink(destination: DebugView()) {
                        Label("Debug Console", systemImage: "terminal")
                            .foregroundColor(.orange)
                    }
                    #endif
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
