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
    
    init(selectedFiles: Binding<[FileItem]>, selectionLimit: Int = 0) {
        self._selectedFiles = selectedFiles
        self.selectionLimit = selectionLimit
    }
    
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .any(of: [.images, .videos])
        configuration.selectionLimit = selectionLimit
        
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
            picker.dismiss(animated: true)
            
            var fileItems: [FileItem] = []
            let group = DispatchGroup()
            
            for result in results {
                group.enter()
                
                if result.itemProvider.canLoadObject(ofClass: UIImage.self) {
                    result.itemProvider.loadObject(ofClass: UIImage.self) { object, error in
                        defer { group.leave() }
                        
                        if let image = object as? UIImage,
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
                                
                                DispatchQueue.main.async {
                                    fileItems.append(fileItem)
                                }
                            } catch {
                                print("Error saving image: \(error)")
                            }
                        }
                    }
                } else if result.itemProvider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
                    result.itemProvider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { url, error in
                        defer { group.leave() }
                        
                        if let url = url {
                            do {
                                let attributes = try url.resourceValues(forKeys: [.fileSizeKey])
                                let fileName = "VID_\(Date().timeIntervalSince1970).mov"
                                
                                let fileItem = FileItem(
                                    url: url,
                                    name: fileName,
                                    size: Int64(attributes.fileSize ?? 0),
                                    mimeType: "video/quicktime",
                                    createdDate: Date(),
                                    modifiedDate: Date(),
                                    isDirectory: false
                                )
                                
                                DispatchQueue.main.async {
                                    fileItems.append(fileItem)
                                }
                            } catch {
                                print("Error accessing video: \(error)")
                            }
                        }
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
