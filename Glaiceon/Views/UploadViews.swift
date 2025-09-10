import SwiftUI
import PhotosUI

// MARK: - Upload Dialog View
struct UploadDialogView: View {
    let fileItem: FileItem
    let onUpload: (String, String?, String?) -> Void
    
    @Environment(\.presentationMode) var presentationMode
    @State private var fileName: String
    @State private var description = ""
    @State private var category = ""
    
    init(fileItem: FileItem, onUpload: @escaping (String, String?, String?) -> Void) {
        self.fileItem = fileItem
        self.onUpload = onUpload
        self._fileName = State(initialValue: fileItem.name)
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // File Preview
                VStack {
                    if fileItem.isImage {
                        AsyncImage(url: fileItem.url) { phase in
                            switch phase {
                            case .success(let image):
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                            case .failure(_):
                                Rectangle()
                                    .fill(Color.gray.opacity(0.3))
                                    .overlay(
                                        VStack {
                                            Image(systemName: "photo")
                                                .font(.largeTitle)
                                                .foregroundColor(.gray)
                                            Text("Failed to load image")
                                                .font(.caption)
                                                .foregroundColor(.gray)
                                        }
                                    )
                            case .empty:
                                Rectangle()
                                    .fill(Color.gray.opacity(0.3))
                                    .overlay(
                                        VStack {
                                            ProgressView()
                                                .scaleEffect(1.2)
                                            Text("Loading...")
                                                .font(.caption)
                                                .foregroundColor(.gray)
                                                .padding(.top, 8)
                                        }
                                    )
                            @unknown default:
                                Rectangle()
                                    .fill(Color.gray.opacity(0.3))
                                    .overlay(
                                        Image(systemName: "photo")
                                            .font(.largeTitle)
                                            .foregroundColor(.gray)
                                    )
                            }
                        }
                        .frame(height: 200)
                        .cornerRadius(12)
                    } else {
                        VStack {
                            Image(systemName: fileIcon(for: fileItem))
                                .font(.system(size: 60))
                                .foregroundColor(fileIconColor(for: fileItem))
                            
                            Text(fileItem.name)
                                .font(.caption)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                        }
                        .frame(height: 200)
                        .frame(maxWidth: .infinity)
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                    }
                    
                    // File info
                    HStack {
                        Text("Size: \(formatFileSize(fileItem.size))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Spacer()
                        
                        Text("Type: \(fileItem.fileExtension.uppercased())")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                
                // Upload Form
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("File Name")
                            .font(.headline)
                            .foregroundColor(.secondary)
                        
                        TextField("Enter file name", text: $fileName)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Description (Optional)")
                            .font(.headline)
                            .foregroundColor(.secondary)
                        
                        TextField("Enter description", text: $description, axis: .vertical)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .lineLimit(3, reservesSpace: true)
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Category (Optional)")
                            .font(.headline)
                            .foregroundColor(.secondary)
                        
                        TextField("Enter category", text: $category)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                    }
                }
                
                Spacer()
            }
            .padding()
            .navigationTitle("Upload File")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Upload") {
                        onUpload(
                            fileName.isEmpty ? fileItem.name : fileName,
                            description.isEmpty ? nil : description,
                            category.isEmpty ? nil : category
                        )
                        presentationMode.wrappedValue.dismiss()
                    }
                    .disabled(fileName.isEmpty)
                }
            }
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

// MARK: - Auto Upload Settings View
struct AutoUploadSettingsView: View {
    @StateObject private var fileMonitor = FileMonitorService.shared
    @EnvironmentObject private var backgroundTaskService: BackgroundTaskService
    @Environment(\.presentationMode) var presentationMode
    
    @State private var settings: AutoUploadSettings
    @State private var showingPhotosPermission = false
    @State private var showingBackgroundRefreshAlert = false
    
    init() {
        self._settings = State(initialValue: FileMonitorService.shared.autoUploadSettings)
    }
    
    var body: some View {
        NavigationView {
            List {
                // Enable/Disable Section
                Section {
                    Toggle("Auto Upload", isOn: $settings.isEnabled)
                        .onChange(of: settings.isEnabled) { _, enabled in
                            if enabled {
                                requestPermissions()
                            }
                            updateSettings()
                        }
                    
                    if settings.isEnabled {
                        HStack {
                            Text("Status")
                            Spacer()
                            Text(fileMonitor.isMonitoring ? "Monitoring" : "Not Monitoring")
                                .foregroundColor(fileMonitor.isMonitoring ? .green : .orange)
                        }
                    }
                } header: {
                    Text("Auto Upload")
                } footer: {
                    Text("Automatically upload new photos, videos, and documents to your archive")
                }
                
                // Background Upload Section
                if settings.isEnabled {
                    Section {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Background Upload")
                                    .font(.headline)
                                Text("Upload files even when app is closed")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            if backgroundTaskService.isBackgroundRefreshEnabled {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                            } else {
                                Button("Enable") {
                                    showingBackgroundRefreshAlert = true
                                }
                                .font(.caption)
                                .foregroundColor(.blue)
                            }
                        }
                        
                        if !backgroundTaskService.isBackgroundRefreshEnabled {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.orange)
                                
                                Text("Background App Refresh is disabled. Enable it in Settings for automatic uploads when the app is closed.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Button("Test Background Sync") {
                            backgroundTaskService.triggerBackgroundSync()
                        }
                        .font(.caption)
                        .foregroundColor(.blue)
                        
                        Button("Force Background Execution") {
                            backgroundTaskService.forceBackgroundExecution()
                        }
                        .font(.caption)
                        .foregroundColor(.orange)
                        
                    } header: {
                        Text("Background Processing")
                    } footer: {
                        Text("Requires Background App Refresh to be enabled in iOS Settings")
                    }
                }
                
                if settings.isEnabled {
                    // Upload Preferences
                    Section {
                        Toggle("WiFi Only", isOn: $settings.wifiOnly)
                            .onChange(of: settings.wifiOnly) { _, _ in
                                updateSettings()
                            }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Auto Category")
                            TextField("Category for auto-uploaded files", text: $settings.autoCategory)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                        }
                        .onChange(of: settings.autoCategory) { _, _ in
                            updateSettings()
                        }
                    } header: {
                        Text("Upload Preferences")
                    }
                    
                    // File Size Limit
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Maximum File Size")
                                Spacer()
                                Text(formatFileSize(settings.maxFileSize))
                                    .foregroundColor(.secondary)
                            }
                            
                            Slider(
                                value: Binding(
                                    get: { Double(settings.maxFileSize) },
                                    set: { settings.maxFileSize = Int64($0) }
                                ),
                                in: 1_000_000...1_000_000_000, // 1MB to 1GB
                                step: 1_000_000
                            )
                            .onChange(of: settings.maxFileSize) { _, _ in
                                updateSettings()
                            }
                        }
                    } header: {
                        Text("File Size Limit")
                    }
                    
                    // File Types
                    Section {
                        FileTypeToggle(
                            title: "Images",
                            icon: "photo",
                            utType: "public.image",
                            isEnabled: Binding(
                                get: { settings.allowedFileTypes.contains("public.image") },
                                set: { enabled in
                                    if enabled {
                                        settings.allowedFileTypes.insert("public.image")
                                    } else {
                                        settings.allowedFileTypes.remove("public.image")
                                    }
                                    updateSettings()
                                }
                            )
                        )
                        
                        FileTypeToggle(
                            title: "Videos",
                            icon: "video",
                            utType: "public.movie",
                            isEnabled: Binding(
                                get: { settings.allowedFileTypes.contains("public.movie") },
                                set: { enabled in
                                    if enabled {
                                        settings.allowedFileTypes.insert("public.movie")
                                    } else {
                                        settings.allowedFileTypes.remove("public.movie")
                                    }
                                    updateSettings()
                                }
                            )
                        )
                        
                        FileTypeToggle(
                            title: "Audio",
                            icon: "music.note",
                            utType: "public.audio",
                            isEnabled: Binding(
                                get: { settings.allowedFileTypes.contains("public.audio") },
                                set: { enabled in
                                    if enabled {
                                        settings.allowedFileTypes.insert("public.audio")
                                    } else {
                                        settings.allowedFileTypes.remove("public.audio")
                                    }
                                    updateSettings()
                                }
                            )
                        )
                        
                        FileTypeToggle(
                            title: "Documents",
                            icon: "doc.text",
                            utType: "public.text",
                            isEnabled: Binding(
                                get: { settings.allowedFileTypes.contains("public.text") },
                                set: { enabled in
                                    if enabled {
                                        settings.allowedFileTypes.insert("public.text")
                                    } else {
                                        settings.allowedFileTypes.remove("public.text")
                                    }
                                    updateSettings()
                                }
                            )
                        )
                    } header: {
                        Text("File Types")
                    } footer: {
                        Text("Select which file types to automatically upload")
                    }
                }
            }
            .navigationTitle("Auto Upload Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
            .alert("Background App Refresh Required", isPresented: $showingBackgroundRefreshAlert) {
                Button("Open Settings") {
                    backgroundTaskService.openBackgroundAppRefreshSettings()
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("To enable automatic uploads when the app is closed, please enable Background App Refresh for Glaiceon in iOS Settings.")
            }
        }
    }
    
    private func updateSettings() {
        fileMonitor.updateSettings(settings)
    }
    
    private func requestPermissions() {
        // Request Photos permission
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            DispatchQueue.main.async {
                if status != .authorized {
                    showingPhotosPermission = true
                }
            }
        }
    }
    
    private func formatFileSize(_ size: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: size)
    }
}

// MARK: - File Type Toggle
struct FileTypeToggle: View {
    let title: String
    let icon: String
    let utType: String
    @Binding var isEnabled: Bool
    
    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(isEnabled ? .blue : .gray)
                .frame(width: 24)
            
            Text(title)
            
            Spacer()
            
            Toggle("", isOn: $isEnabled)
                .labelsHidden()
        }
    }
}

// MARK: - Preview
struct UploadDialogView_Previews: PreviewProvider {
    static var previews: some View {
        UploadDialogView(
            fileItem: FileItem(
                url: URL(string: "file:///tmp/test.jpg")!,
                name: "test.jpg",
                size: 1024000,
                mimeType: "image/jpeg",
                createdDate: Date(),
                modifiedDate: Date(),
                isDirectory: false
            )
        ) { _, _, _ in }
    }
}

struct AutoUploadSettingsView_Previews: PreviewProvider {
    static var previews: some View {
        AutoUploadSettingsView()
    }
}
