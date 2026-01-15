import Foundation

class DocumentManager {
    static let shared = DocumentManager()

    private let fileManager = FileManager.default
    private let appFolderName = "Marky McMarkface"
    private let metadataFileName = ".metadata.json"

    var appDirectory: URL {
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        return documentsURL.appendingPathComponent(appFolderName)
    }

    private init() {
        createAppDirectoryIfNeeded()
    }

    // MARK: - Directory Management

    private func createAppDirectoryIfNeeded() {
        if !fileManager.fileExists(atPath: appDirectory.path) {
            do {
                try fileManager.createDirectory(at: appDirectory, withIntermediateDirectories: true)
            } catch {
                print("Error creating app directory: \(error)")
            }
        }
    }

    private func folderURL(for folder: Folder) -> URL {
        appDirectory.appendingPathComponent(folder.name)
    }

    private func documentURL(for document: MarkdownDocument, in folder: Folder? = nil) -> URL {
        if let folder = folder {
            return folderURL(for: folder).appendingPathComponent(document.fileName)
        }
        return appDirectory.appendingPathComponent(document.fileName)
    }

    // MARK: - Metadata Management

    private struct Metadata: Codable {
        var documents: [DocumentMetadata]
        var folders: [FolderMetadata]
    }

    private struct DocumentMetadata: Codable {
        let id: UUID
        var title: String
        var folderID: UUID?
        var createdAt: Date
        var modifiedAt: Date
    }

    private struct FolderMetadata: Codable {
        let id: UUID
        var name: String
        var createdAt: Date
        var modifiedAt: Date
    }

    private var metadataURL: URL {
        appDirectory.appendingPathComponent(metadataFileName)
    }

    private func loadMetadata() -> Metadata {
        guard fileManager.fileExists(atPath: metadataURL.path),
              let data = try? Data(contentsOf: metadataURL),
              let metadata = try? JSONDecoder().decode(Metadata.self, from: data) else {
            return Metadata(documents: [], folders: [])
        }
        return metadata
    }

    private func saveMetadata(_ metadata: Metadata) {
        do {
            let data = try JSONEncoder().encode(metadata)
            try data.write(to: metadataURL)
        } catch {
            print("Error saving metadata: \(error)")
        }
    }

    // MARK: - Document Operations

    func loadDocuments() -> [MarkdownDocument] {
        let metadata = loadMetadata()
        var documents: [MarkdownDocument] = []

        for docMeta in metadata.documents {
            let folder = metadata.folders.first { $0.id == docMeta.folderID }
            let folderDir = folder.map { appDirectory.appendingPathComponent($0.name) } ?? appDirectory
            let fileURL = folderDir.appendingPathComponent("\(docMeta.title).md")

            if let content = try? String(contentsOf: fileURL, encoding: .utf8) {
                var doc = MarkdownDocument(
                    id: docMeta.id,
                    title: docMeta.title,
                    content: content,
                    folderID: docMeta.folderID
                )
                doc.createdAt = docMeta.createdAt
                doc.modifiedAt = docMeta.modifiedAt
                documents.append(doc)
            }
        }

        // Also scan for any .md files not in metadata
        scanForNewDocuments(&documents, in: appDirectory, folderID: nil, metadata: metadata)

        return documents
    }

    private func scanForNewDocuments(_ documents: inout [MarkdownDocument], in directory: URL, folderID: UUID?, metadata: Metadata) {
        guard let files = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }

        for file in files where file.pathExtension == "md" {
            let title = file.deletingPathExtension().lastPathComponent
            let existingDoc = metadata.documents.first { $0.title == title && $0.folderID == folderID }

            if existingDoc == nil {
                if let content = try? String(contentsOf: file, encoding: .utf8) {
                    let doc = MarkdownDocument(title: title, content: content, folderID: folderID)
                    documents.append(doc)
                }
            }
        }
    }

    func saveDocument(_ document: MarkdownDocument) {
        var metadata = loadMetadata()

        // Get folder if exists
        let folder = metadata.folders.first { $0.id == document.folderID }
        let targetDir = folder.map { appDirectory.appendingPathComponent($0.name) } ?? appDirectory

        // Create folder directory if needed
        if folder != nil && !fileManager.fileExists(atPath: targetDir.path) {
            try? fileManager.createDirectory(at: targetDir, withIntermediateDirectories: true)
        }

        // Save the markdown file
        let fileURL = targetDir.appendingPathComponent(document.fileName)
        do {
            try document.content.write(to: fileURL, atomically: true, encoding: .utf8)
        } catch {
            print("Error saving document: \(error)")
        }

        // Update metadata
        if let index = metadata.documents.firstIndex(where: { $0.id == document.id }) {
            metadata.documents[index] = DocumentMetadata(
                id: document.id,
                title: document.title,
                folderID: document.folderID,
                createdAt: document.createdAt,
                modifiedAt: document.modifiedAt
            )
        } else {
            metadata.documents.append(DocumentMetadata(
                id: document.id,
                title: document.title,
                folderID: document.folderID,
                createdAt: document.createdAt,
                modifiedAt: document.modifiedAt
            ))
        }

        saveMetadata(metadata)
    }

    func renameDocument(_ document: MarkdownDocument, to newTitle: String) {
        var metadata = loadMetadata()
        let folder = metadata.folders.first { $0.id == document.folderID }
        let targetDir = folder.map { appDirectory.appendingPathComponent($0.name) } ?? appDirectory

        let oldURL = targetDir.appendingPathComponent(document.fileName)
        let newURL = targetDir.appendingPathComponent("\(newTitle).md")

        do {
            try fileManager.moveItem(at: oldURL, to: newURL)
        } catch {
            print("Error renaming document: \(error)")
        }

        // Update metadata
        if let index = metadata.documents.firstIndex(where: { $0.id == document.id }) {
            metadata.documents[index].title = newTitle
            metadata.documents[index].modifiedAt = Date()
        }
        saveMetadata(metadata)
    }

    func deleteDocument(_ document: MarkdownDocument) {
        var metadata = loadMetadata()
        let folder = metadata.folders.first { $0.id == document.folderID }
        let targetDir = folder.map { appDirectory.appendingPathComponent($0.name) } ?? appDirectory

        let fileURL = targetDir.appendingPathComponent(document.fileName)

        do {
            try fileManager.removeItem(at: fileURL)
        } catch {
            print("Error deleting document: \(error)")
        }

        metadata.documents.removeAll { $0.id == document.id }
        saveMetadata(metadata)
    }

    // MARK: - Folder Operations

    func loadFolders() -> [Folder] {
        let metadata = loadMetadata()
        return metadata.folders.map { meta in
            var folder = Folder(id: meta.id, name: meta.name)
            folder.createdAt = meta.createdAt
            folder.modifiedAt = meta.modifiedAt
            return folder
        }
    }

    func saveFolder(_ folder: Folder) {
        var metadata = loadMetadata()
        let folderDir = appDirectory.appendingPathComponent(folder.name)

        // Create folder directory
        if !fileManager.fileExists(atPath: folderDir.path) {
            do {
                try fileManager.createDirectory(at: folderDir, withIntermediateDirectories: true)
            } catch {
                print("Error creating folder: \(error)")
            }
        }

        // Update metadata
        if let index = metadata.folders.firstIndex(where: { $0.id == folder.id }) {
            metadata.folders[index] = FolderMetadata(
                id: folder.id,
                name: folder.name,
                createdAt: folder.createdAt,
                modifiedAt: folder.modifiedAt
            )
        } else {
            metadata.folders.append(FolderMetadata(
                id: folder.id,
                name: folder.name,
                createdAt: folder.createdAt,
                modifiedAt: folder.modifiedAt
            ))
        }

        saveMetadata(metadata)
    }

    func renameFolder(_ folder: Folder, to newName: String) {
        var metadata = loadMetadata()
        let oldURL = appDirectory.appendingPathComponent(folder.name)
        let newURL = appDirectory.appendingPathComponent(newName)

        do {
            try fileManager.moveItem(at: oldURL, to: newURL)
        } catch {
            print("Error renaming folder: \(error)")
        }

        // Update metadata
        if let index = metadata.folders.firstIndex(where: { $0.id == folder.id }) {
            metadata.folders[index].name = newName
            metadata.folders[index].modifiedAt = Date()
        }
        saveMetadata(metadata)
    }

    func deleteFolder(_ folder: Folder) {
        var metadata = loadMetadata()
        let folderDir = appDirectory.appendingPathComponent(folder.name)

        // Move any documents to root before deleting
        if let contents = try? fileManager.contentsOfDirectory(at: folderDir, includingPropertiesForKeys: nil) {
            for file in contents where file.pathExtension == "md" {
                let destURL = appDirectory.appendingPathComponent(file.lastPathComponent)
                try? fileManager.moveItem(at: file, to: destURL)
            }
        }

        do {
            try fileManager.removeItem(at: folderDir)
        } catch {
            print("Error deleting folder: \(error)")
        }

        metadata.folders.removeAll { $0.id == folder.id }
        saveMetadata(metadata)
    }
}
