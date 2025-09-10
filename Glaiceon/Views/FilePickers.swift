import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// MARK: - Document Picker
struct DocumentPickerView: UIViewControllerRepresentable {
    @Binding var selectedFiles: [FileItem]
    let allowedTypes: [UTType]
    let allowsMultipleSelection: Bool
    
    init(selectedFiles: Binding<[FileItem]>, allowedTypes: [UTType] = [.item], allowsMultipleSelection: Bool = true) {
        self._selectedFiles = selectedFiles
        self.allowedTypes = allowedTypes
        self.allowsMultipleSelection = allowsMultipleSelection
    }
    
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: allowedTypes, asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = allowsMultipleSelection
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: DocumentPickerView
        
        init(_ parent: DocumentPickerView) {
            self.parent = parent
        }
        
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            var fileItems: [FileItem] = []
            
            for url in urls {
                do {
                    // Start accessing security-scoped resource
                    let hasAccess = url.startAccessingSecurityScopedResource()
                    defer {
                        if hasAccess {
                            url.stopAccessingSecurityScopedResource()
                        }
                    }
                    
                    let attributes = try url.resourceValues(forKeys: [
                        .fileSizeKey,
                        .creationDateKey,
                        .contentModificationDateKey,
                        .isDirectoryKey
                    ])
                    
                    let fileItem = FileItem(
                        url: url,
                        name: url.lastPathComponent,
                        size: Int64(attributes.fileSize ?? 0),
                        mimeType: url.mimeType() ?? "application/octet-stream",
                        createdDate: attributes.creationDate ?? Date(),
                        modifiedDate: attributes.contentModificationDate ?? Date(),
                        isDirectory: attributes.isDirectory ?? false
                    )
                    
                    fileItems.append(fileItem)
                } catch {
                    print("Error accessing file: \(error)")
                }
            }
            
            DispatchQueue.main.async {
                self.parent.selectedFiles = fileItems
            }
        }
    }
}

// MARK: - Photo Picker
struct PhotoPickerView: UIViewControllerRepresentable {
    @Binding var selectedFiles: [FileItem]
    let selectionLimit: Int
    @Environment(\.presentationMode) var presentationMode
    
    init(selectedFiles: Binding<[FileItem]>, selectionLimit: Int = 0) {
        self._selectedFiles = selectedFiles
        self.selectionLimit = selectionLimit
    }
    
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: PHPhotoLibrary.shared())
        configuration.filter = .any(of: [.images, .videos])
        configuration.selectionLimit = selectionLimit
        configuration.preferredAssetRepresentationMode = .current
        
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }
    
    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoPickerView
        
        init(_ parent: PhotoPickerView) {
            self.parent = parent
        }
        
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            // Dismiss picker first
            DispatchQueue.main.async {
                self.parent.presentationMode.wrappedValue.dismiss()
            }
            
            guard !results.isEmpty else {
                return
            }
            
            var fileItems: [FileItem] = []
            let group = DispatchGroup()
            
            for (index, result) in results.enumerated() {
                group.enter()
                
                // Try to load as image first
                if result.itemProvider.canLoadObject(ofClass: UIImage.self) {
                    result.itemProvider.loadObject(ofClass: UIImage.self) { [weak self] object, error in
                        defer { group.leave() }
                        
                        guard let self = self else { return }
                        
                        if let error = error {
                            print("Error loading image: \(error)")
                            return
                        }
                        
                        if let image = object as? UIImage {
                            let fileName = "IMG_\(Int(Date().timeIntervalSince1970))_\(index).jpg"
                            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
                            
                            if let data = image.jpegData(compressionQuality: 0.8) {
                                do {
                                    try data.write(to: tempURL)
                                    
                                    let fileItem = FileItem(
                                        url: tempURL,
                                        name: fileName,
                                        size: Int64(data.count),
                                        mimeType: "image/jpeg",
                                        createdDate: Date(),
                                        modifiedDate: Date(),
                                        isDirectory: false
                                    )
                                    
                                    fileItems.append(fileItem)
                                } catch {
                                    print("Error saving image: \(error)")
                                }
                            }
                        }
                    }
                }
                // Try to load as video
                else if result.itemProvider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
                    result.itemProvider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { [weak self] url, error in
                        defer { group.leave() }
                        
                        guard let self = self else { return }
                        
                        if let error = error {
                            print("Error loading video: \(error)")
                            return
                        }
                        
                        if let url = url {
                            do {
                                let attributes = try url.resourceValues(forKeys: [.fileSizeKey])
                                let fileName = "VID_\(Int(Date().timeIntervalSince1970))_\(index).mov"
                                
                                // Copy to temp directory
                                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
                                try FileManager.default.copyItem(at: url, to: tempURL)
                                
                                let fileItem = FileItem(
                                    url: tempURL,
                                    name: fileName,
                                    size: Int64(attributes.fileSize ?? 0),
                                    mimeType: "video/quicktime",
                                    createdDate: Date(),
                                    modifiedDate: Date(),
                                    isDirectory: false
                                )
                                
                                fileItems.append(fileItem)
                            } catch {
                                print("Error processing video: \(error)")
                            }
                        }
                    }
                }
                // Fallback: try to load data representation
                else {
                    let typeIdentifiers = result.itemProvider.registeredTypeIdentifiers
                    if let typeIdentifier = typeIdentifiers.first {
                        result.itemProvider.loadDataRepresentation(forTypeIdentifier: typeIdentifier) { [weak self] data, error in
                            defer { group.leave() }
                            
                            guard let self = self else { return }
                            
                            if let error = error {
                                print("Error loading data: \(error)")
                                return
                            }
                            
                            if let data = data {
                                let fileName = "FILE_\(Int(Date().timeIntervalSince1970))_\(index)"
                                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
                                
                                do {
                                    try data.write(to: tempURL)
                                    
                                    let fileItem = FileItem(
                                        url: tempURL,
                                        name: fileName,
                                        size: Int64(data.count),
                                        mimeType: typeIdentifier,
                                        createdDate: Date(),
                                        modifiedDate: Date(),
                                        isDirectory: false
                                    )
                                    
                                    fileItems.append(fileItem)
                                } catch {
                                    print("Error saving file: \(error)")
                                }
                            }
                        }
                    } else {
                        group.leave()
                    }
                }
            }
            
            group.notify(queue: .main) {
                self.parent.selectedFiles = fileItems
            }
        }
    }
}

// MARK: - Camera View
struct CameraView: UIViewControllerRepresentable {
    @Binding var selectedFile: FileItem?
    @Environment(\.presentationMode) var presentationMode
    
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = .camera
        picker.mediaTypes = ["public.image", "public.movie"]
        picker.allowsEditing = false
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView
        
        init(_ parent: CameraView) {
            self.parent = parent
        }
        
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            
            if let image = info[.originalImage] as? UIImage,
               let data = image.jpegData(compressionQuality: 0.8) {
                
                let fileName = "IMG_\(Date().timeIntervalSince1970).jpg"
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
                
                do {
                    try data.write(to: tempURL)
                    
                    let fileItem = FileItem(
                        url: tempURL,
                        name: fileName,
                        size: Int64(data.count),
                        mimeType: "image/jpeg",
                        createdDate: Date(),
                        modifiedDate: Date(),
                        isDirectory: false
                    )
                    
                    parent.selectedFile = fileItem
                } catch {
                    print("Error saving image: \(error)")
                }
                
            } else if let videoURL = info[.mediaURL] as? URL {
                do {
                    let attributes = try videoURL.resourceValues(forKeys: [.fileSizeKey])
                    let fileName = "VID_\(Date().timeIntervalSince1970).mov"
                    
                    let fileItem = FileItem(
                        url: videoURL,
                        name: fileName,
                        size: Int64(attributes.fileSize ?? 0),
                        mimeType: "video/quicktime",
                        createdDate: Date(),
                        modifiedDate: Date(),
                        isDirectory: false
                    )
                    
                    parent.selectedFile = fileItem
                } catch {
                    print("Error accessing video: \(error)")
                }
            }
            
            parent.presentationMode.wrappedValue.dismiss()
        }
        
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.presentationMode.wrappedValue.dismiss()
        }
    }
}
