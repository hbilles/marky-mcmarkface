import Foundation

enum DocumentError: LocalizedError {
    case directoryNotFound
    case saveFailed(String)
    case renameFailed(String)
    case deleteFailed(String)
    case folderCreationFailed(String)
    case metadataSaveFailed(String)

    var errorDescription: String? {
        switch self {
        case .directoryNotFound:
            return "Could not locate the Documents directory."
        case .saveFailed(let detail):
            return "Failed to save document: \(detail)"
        case .renameFailed(let detail):
            return "Failed to rename: \(detail)"
        case .deleteFailed(let detail):
            return "Failed to delete: \(detail)"
        case .folderCreationFailed(let detail):
            return "Failed to create folder: \(detail)"
        case .metadataSaveFailed(let detail):
            return "Failed to save metadata: \(detail)"
        }
    }
}

class DocumentManager {
    static let shared = DocumentManager()

    private let fileManager = FileManager.default
    private let appFolderName = "Marky McMarkface"
    private let metadataFileName = ".metadata.json"
    private let appDirectoryOverride: URL?

    var appDirectory: URL {
        if let appDirectoryOverride {
            return appDirectoryOverride
        }
        guard let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            // Fallback to a temporary directory -- callers should handle errors
            return fileManager.temporaryDirectory.appendingPathComponent(appFolderName)
        }
        return documentsURL.appendingPathComponent(appFolderName)
    }

    init(appDirectory: URL? = nil) {
        self.appDirectoryOverride = appDirectory
        try? createAppDirectoryIfNeeded()
    }

    // MARK: - Directory Management

    private func createAppDirectoryIfNeeded() throws {
        if !fileManager.fileExists(atPath: appDirectory.path) {
            do {
                try fileManager.createDirectory(at: appDirectory, withIntermediateDirectories: true)
            } catch {
                throw DocumentError.folderCreationFailed(error.localizedDescription)
            }
        }
    }

    private static func sanitizedFileComponent(_ value: String, fallback: String) -> String {
        let sanitized = value
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: "\0", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if sanitized.isEmpty || sanitized == "." || sanitized == ".." {
            return fallback
        }
        return sanitized
    }

    private static func storageFileName(for document: MarkdownDocument) -> String {
        let safeTitle = sanitizedFileComponent(document.title, fallback: "Untitled")
        return "\(safeTitle).md"
    }

    private static func storageDirectoryName(for folder: Folder) -> String {
        let safeName = sanitizedFileComponent(folder.name, fallback: "Folder")
        return safeName
    }

    private func uniqueFileName(
        for title: String,
        in directory: URL,
        metadata: Metadata,
        folderID: UUID?,
        excluding documentID: UUID,
        currentFileName: String? = nil
    ) -> String {
        let baseName = Self.sanitizedFileComponent(title, fallback: "Untitled")
        let occupiedFileNames = Set(metadata.documents.compactMap { document -> String? in
            guard document.id != documentID,
                  document.folderID == folderID else { return nil }
            return document.fileName
        })

        var suffix = 1
        while true {
            let candidate = suffix == 1 ? "\(baseName).md" : "\(baseName) \(suffix).md"
            let candidateURL = directory.appendingPathComponent(candidate)
            let isCurrentFile = candidate == currentFileName
            let existsOnDisk = fileManager.fileExists(atPath: candidateURL.path)
            if !occupiedFileNames.contains(candidate) && (!existsOnDisk || isCurrentFile) {
                return candidate
            }
            suffix += 1
        }
    }

    private func uniqueDirectoryName(
        for name: String,
        metadata: Metadata,
        excluding folderID: UUID,
        currentDirectoryName: String? = nil
    ) -> String {
        let baseName = Self.sanitizedFileComponent(name, fallback: "Folder")
        let occupiedDirectoryNames = Set(metadata.folders.compactMap { folder -> String? in
            guard folder.id != folderID else { return nil }
            return folder.directoryName
        })

        var suffix = 1
        while true {
            let candidate = suffix == 1 ? baseName : "\(baseName) \(suffix)"
            let candidateURL = appDirectory.appendingPathComponent(candidate)
            let isCurrentDirectory = candidate == currentDirectoryName
            let existsOnDisk = fileManager.fileExists(atPath: candidateURL.path)
            if !occupiedDirectoryNames.contains(candidate) && (!existsOnDisk || isCurrentDirectory) {
                return candidate
            }
            suffix += 1
        }
    }

    private func isGeneratedUUIDFileName(_ fileName: String, for documentID: UUID) -> Bool {
        fileName == "\(documentID.uuidString).md" || fileName.hasSuffix("-\(documentID.uuidString).md")
    }

    private func folderURL(for folderMeta: FolderMetadata) -> URL {
        appDirectory.appendingPathComponent(folderMeta.directoryName ?? folderMeta.id.uuidString)
    }

    private func folderURL(for folder: Folder) -> URL {
        let metadata = loadMetadata()
        if let folderMeta = metadata.folders.first(where: { $0.id == folder.id }) {
            return folderURL(for: folderMeta)
        }
        return appDirectory.appendingPathComponent(Self.storageDirectoryName(for: folder))
    }

    func documentURL(for document: MarkdownDocument, folders: [Folder] = []) -> URL {
        let metadata = loadMetadata()
        let folder = folders.first { $0.id == document.folderID }
        let folderMeta = metadata.folders.first { $0.id == document.folderID }
        let directory: URL
        if let folderMeta {
            directory = folderURL(for: folderMeta)
        } else if let folder {
            directory = folderURL(for: folder)
        } else {
            directory = appDirectory
        }
        let fileName = metadata.documents.first(where: { $0.id == document.id })?.fileName
            ?? Self.storageFileName(for: document)
        return directory.appendingPathComponent(fileName)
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
        var fileName: String?
    }

    private struct FolderMetadata: Codable {
        let id: UUID
        var name: String
        var createdAt: Date
        var modifiedAt: Date
        var directoryName: String?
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

    private func saveMetadata(_ metadata: Metadata) throws {
        do {
            let data = try JSONEncoder().encode(metadata)
            try data.write(to: metadataURL, options: .atomic)
        } catch {
            throw DocumentError.metadataSaveFailed(error.localizedDescription)
        }
    }

    // MARK: - Document Operations

    func loadDocuments() -> [MarkdownDocument] {
        var metadata = loadMetadata()
        var documents: [MarkdownDocument] = []
        var metadataChanged = false

        migrateFolderStorageIfNeeded(&metadata, changed: &metadataChanged)

        for index in metadata.documents.indices {
            if metadata.documents[index].fileName == nil {
                let directory = directoryURL(for: metadata.documents[index].folderID, metadata: metadata)
                metadata.documents[index].fileName = uniqueFileName(
                    for: metadata.documents[index].title,
                    in: directory,
                    metadata: metadata,
                    folderID: metadata.documents[index].folderID,
                    excluding: metadata.documents[index].id
                )
                metadataChanged = true
            }

            if let fileURL = resolveDocumentURL(for: metadata.documents[index], metadata: metadata, changed: &metadataChanged),
               let content = try? String(contentsOf: fileURL, encoding: .utf8) {
                migrateGeneratedDocumentFileNameIfNeeded(
                    at: index,
                    from: fileURL,
                    metadata: &metadata,
                    changed: &metadataChanged
                )
                var doc = MarkdownDocument(
                    id: metadata.documents[index].id,
                    title: metadata.documents[index].title,
                    content: content,
                    folderID: metadata.documents[index].folderID
                )
                doc.createdAt = metadata.documents[index].createdAt
                doc.modifiedAt = metadata.documents[index].modifiedAt
                documents.append(doc)
            }
        }

        // Also scan for any .md files not in metadata
        scanForNewDocuments(&documents, metadata: &metadata, changed: &metadataChanged)

        if metadataChanged {
            try? saveMetadata(metadata)
        }

        return documents
    }

    private func resolveDocumentURL(for document: DocumentMetadata, metadata: Metadata, changed: inout Bool) -> URL? {
        let targetDir = directoryURL(for: document.folderID, metadata: metadata)
        let canonicalURL = targetDir.appendingPathComponent(document.fileName ?? "\(Self.sanitizedFileComponent(document.title, fallback: "Untitled")).md")

        if fileManager.fileExists(atPath: canonicalURL.path) {
            return canonicalURL
        }

        for legacyURL in legacyDocumentURLs(for: document, metadata: metadata) where fileManager.fileExists(atPath: legacyURL.path) {
            do {
                try createDirectoryIfNeeded(targetDir)
                try fileManager.moveItem(at: legacyURL, to: canonicalURL)
                changed = true
                return canonicalURL
            } catch {
                return legacyURL
            }
        }

        return nil
    }

    private func migrateGeneratedDocumentFileNameIfNeeded(
        at index: Int,
        from currentURL: URL,
        metadata: inout Metadata,
        changed: inout Bool
    ) {
        guard let currentFileName = metadata.documents[index].fileName,
              isGeneratedUUIDFileName(currentFileName, for: metadata.documents[index].id) else {
            return
        }

        let directory = currentURL.deletingLastPathComponent()
        let readableFileName = uniqueFileName(
            for: metadata.documents[index].title,
            in: directory,
            metadata: metadata,
            folderID: metadata.documents[index].folderID,
            excluding: metadata.documents[index].id,
            currentFileName: currentFileName
        )
        guard readableFileName != currentFileName else { return }

        let readableURL = directory.appendingPathComponent(readableFileName)
        do {
            try fileManager.moveItem(at: currentURL, to: readableURL)
            metadata.documents[index].fileName = readableFileName
            changed = true
        } catch {
            // Keep using the existing file if Finder renaming is blocked.
        }
    }

    private func legacyDocumentURLs(for document: DocumentMetadata, metadata: Metadata) -> [URL] {
        let folder = metadata.folders.first { $0.id == document.folderID }
        let directories = [
            folder.map { appDirectory.appendingPathComponent($0.name) },
            Optional(directoryURL(for: document.folderID, metadata: metadata))
        ].compactMap { $0 }

        let rawFileName = "\(document.title).md"
        let sanitizedTitle = Self.sanitizedFileComponent(document.title, fallback: "Untitled")
        let sanitizedFileName = "\(sanitizedTitle).md"

        return directories.flatMap { directory in
            [
                directory.appendingPathComponent(rawFileName),
                directory.appendingPathComponent(sanitizedFileName)
            ]
        }
    }

    private func directoryURL(for folderID: UUID?, metadata: Metadata) -> URL {
        guard let folderID,
              let folder = metadata.folders.first(where: { $0.id == folderID }) else {
            return appDirectory
        }
        return folderURL(for: folder)
    }

    private func createDirectoryIfNeeded(_ directory: URL) throws {
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
    }

    private func migrateFolderStorageIfNeeded(_ metadata: inout Metadata, changed: inout Bool) {
        for index in metadata.folders.indices {
            if metadata.folders[index].directoryName == nil {
                let folder = Folder(id: metadata.folders[index].id, name: metadata.folders[index].name)
                metadata.folders[index].directoryName = uniqueDirectoryName(
                    for: folder.name,
                    metadata: metadata,
                    excluding: folder.id
                )
                changed = true
            }
        }
    }

    private func scanForNewDocuments(_ documents: inout [MarkdownDocument], metadata: inout Metadata, changed: inout Bool) {
        scanForNewDocuments(&documents, in: appDirectory, folderID: nil, metadata: &metadata, changed: &changed)
        for folder in metadata.folders {
            scanForNewDocuments(&documents, in: folderURL(for: folder), folderID: folder.id, metadata: &metadata, changed: &changed)
        }
    }

    private func scanForNewDocuments(_ documents: inout [MarkdownDocument], in directory: URL, folderID: UUID?, metadata: inout Metadata, changed: inout Bool) {
        guard let files = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }

        for file in files where file.pathExtension == "md" {
            let knownFile = metadata.documents.contains { meta in
                meta.fileName == file.lastPathComponent &&
                    (meta.folderID == folderID || (meta.folderID == nil && folderID == nil))
            }
            guard !knownFile else { continue }

            let title = file.deletingPathExtension().lastPathComponent
            if let content = try? String(contentsOf: file, encoding: .utf8) {
                var doc = MarkdownDocument(title: title, content: content, folderID: folderID)
                doc.createdAt = (try? file.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? doc.createdAt
                doc.modifiedAt = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? doc.modifiedAt
                documents.append(doc)
                metadata.documents.append(DocumentMetadata(
                    id: doc.id,
                    title: doc.title,
                    folderID: doc.folderID,
                    createdAt: doc.createdAt,
                    modifiedAt: doc.modifiedAt,
                    fileName: file.lastPathComponent
                ))
                changed = true
            }
        }
    }

    func saveDocument(_ document: MarkdownDocument) throws {
        var metadata = loadMetadata()

        let folder = metadata.folders.first { $0.id == document.folderID }
        let targetDir = folder.map { folderURL(for: $0) } ?? appDirectory

        // Create folder directory if needed
        if !fileManager.fileExists(atPath: targetDir.path) {
            do {
                try fileManager.createDirectory(at: targetDir, withIntermediateDirectories: true)
            } catch {
                throw DocumentError.folderCreationFailed(error.localizedDescription)
            }
        }

        // Save the markdown file
        let fileName = metadata.documents.first(where: { $0.id == document.id })?.fileName
            ?? uniqueFileName(
                for: document.title,
                in: targetDir,
                metadata: metadata,
                folderID: document.folderID,
                excluding: document.id
            )
        let fileURL = targetDir.appendingPathComponent(fileName)
        do {
            try document.content.write(to: fileURL, atomically: true, encoding: .utf8)
        } catch {
            throw DocumentError.saveFailed(error.localizedDescription)
        }

        // Update metadata
        if let index = metadata.documents.firstIndex(where: { $0.id == document.id }) {
            metadata.documents[index] = DocumentMetadata(
                id: document.id,
                title: document.title,
                folderID: document.folderID,
                createdAt: document.createdAt,
                modifiedAt: document.modifiedAt,
                fileName: fileName
            )
        } else {
            metadata.documents.append(DocumentMetadata(
                id: document.id,
                title: document.title,
                folderID: document.folderID,
                createdAt: document.createdAt,
                modifiedAt: document.modifiedAt,
                fileName: fileName
            ))
        }

        try saveMetadata(metadata)
    }

    func renameDocument(_ document: MarkdownDocument, to newTitle: String) throws {
        var metadata = loadMetadata()
        if let index = metadata.documents.firstIndex(where: { $0.id == document.id }) {
            let directory = directoryURL(for: document.folderID, metadata: metadata)
            let oldFileName = metadata.documents[index].fileName ?? Self.storageFileName(for: document)
            let oldURL = directory.appendingPathComponent(oldFileName)
            let newFileName = uniqueFileName(
                for: newTitle,
                in: directory,
                metadata: metadata,
                folderID: document.folderID,
                excluding: document.id,
                currentFileName: oldFileName
            )
            let newURL = directory.appendingPathComponent(newFileName)
            if oldURL != newURL, fileManager.fileExists(atPath: oldURL.path) {
                do {
                    try fileManager.moveItem(at: oldURL, to: newURL)
                } catch {
                    throw DocumentError.renameFailed(error.localizedDescription)
                }
            }
            metadata.documents[index].title = newTitle
            metadata.documents[index].modifiedAt = Date()
            metadata.documents[index].fileName = newFileName
        }
        try saveMetadata(metadata)
    }

    func moveDocument(_ document: MarkdownDocument, from oldFolderID: UUID?, to newFolderID: UUID?) throws {
        var metadata = loadMetadata()
        var metadataChanged = false
        migrateFolderStorageIfNeeded(&metadata, changed: &metadataChanged)

        // Resolve old location
        guard let index = metadata.documents.firstIndex(where: { $0.id == document.id }) else {
            try saveDocument(document)
            return
        }
        let fileName = metadata.documents[index].fileName ?? Self.storageFileName(for: document)
        let oldURL = directoryURL(for: oldFolderID, metadata: metadata).appendingPathComponent(fileName)
        let newDirectory = directoryURL(for: newFolderID, metadata: metadata)
        let newFileName = oldFolderID == newFolderID ? fileName : uniqueFileName(
            for: document.title,
            in: newDirectory,
            metadata: metadata,
            folderID: newFolderID,
            excluding: document.id
        )
        let newURL = newDirectory.appendingPathComponent(newFileName)

        if oldURL != newURL, fileManager.fileExists(atPath: oldURL.path) {
            do {
                try createDirectoryIfNeeded(newURL.deletingLastPathComponent())
                try fileManager.moveItem(at: oldURL, to: newURL)
            } catch {
                throw DocumentError.renameFailed(error.localizedDescription)
            }
        }

        metadata.documents[index].folderID = newFolderID
        metadata.documents[index].modifiedAt = document.modifiedAt
        metadata.documents[index].fileName = newFileName
        try saveMetadata(metadata)
    }

    func deleteDocument(_ document: MarkdownDocument) throws {
        var metadata = loadMetadata()
        let fileName = metadata.documents.first(where: { $0.id == document.id })?.fileName
            ?? Self.storageFileName(for: document)
        let fileURL = directoryURL(for: document.folderID, metadata: metadata).appendingPathComponent(fileName)

        if fileManager.fileExists(atPath: fileURL.path) {
            do {
                try fileManager.removeItem(at: fileURL)
            } catch {
                throw DocumentError.deleteFailed(error.localizedDescription)
            }
        }

        metadata.documents.removeAll { $0.id == document.id }
        try saveMetadata(metadata)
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

    func saveFolder(_ folder: Folder) throws {
        var metadata = loadMetadata()
        let directoryName = metadata.folders.first(where: { $0.id == folder.id })?.directoryName
            ?? uniqueDirectoryName(
                for: folder.name,
                metadata: metadata,
                excluding: folder.id
            )
        let folderDir = appDirectory.appendingPathComponent(directoryName)

        // Create folder directory
        if !fileManager.fileExists(atPath: folderDir.path) {
            do {
                try fileManager.createDirectory(at: folderDir, withIntermediateDirectories: true)
            } catch {
                throw DocumentError.folderCreationFailed(error.localizedDescription)
            }
        }

        // Update metadata
        if let index = metadata.folders.firstIndex(where: { $0.id == folder.id }) {
            metadata.folders[index] = FolderMetadata(
                id: folder.id,
                name: folder.name,
                createdAt: folder.createdAt,
                modifiedAt: folder.modifiedAt,
                directoryName: directoryName
            )
        } else {
            metadata.folders.append(FolderMetadata(
                id: folder.id,
                name: folder.name,
                createdAt: folder.createdAt,
                modifiedAt: folder.modifiedAt,
                directoryName: directoryName
            ))
        }

        try saveMetadata(metadata)
    }

    func renameFolder(_ folder: Folder, to newName: String) throws {
        var metadata = loadMetadata()
        if let index = metadata.folders.firstIndex(where: { $0.id == folder.id }) {
            let oldDirectoryName = metadata.folders[index].directoryName ?? Self.storageDirectoryName(for: folder)
            let newDirectoryName = uniqueDirectoryName(
                for: newName,
                metadata: metadata,
                excluding: folder.id,
                currentDirectoryName: oldDirectoryName
            )
            let oldURL = appDirectory.appendingPathComponent(oldDirectoryName)
            let newURL = appDirectory.appendingPathComponent(newDirectoryName)
            if oldURL != newURL, fileManager.fileExists(atPath: oldURL.path) {
                do {
                    try fileManager.moveItem(at: oldURL, to: newURL)
                } catch {
                    throw DocumentError.renameFailed(error.localizedDescription)
                }
            }
            metadata.folders[index].name = newName
            metadata.folders[index].modifiedAt = Date()
            metadata.folders[index].directoryName = newDirectoryName
        }
        try saveMetadata(metadata)
    }

    func deleteFolder(_ folder: Folder) throws {
        var metadata = loadMetadata()
        guard let folderMeta = metadata.folders.first(where: { $0.id == folder.id }) else { return }
        let folderDir = folderURL(for: folderMeta)

        for index in metadata.documents.indices where metadata.documents[index].folderID == folder.id {
            let fileName = metadata.documents[index].fileName ?? "\(metadata.documents[index].id.uuidString).md"
            let sourceURL = folderDir.appendingPathComponent(fileName)
            let destinationFileName = uniqueFileName(
                for: metadata.documents[index].title,
                in: appDirectory,
                metadata: metadata,
                folderID: nil,
                excluding: metadata.documents[index].id
            )
            let destURL = appDirectory.appendingPathComponent(destinationFileName)
            if fileManager.fileExists(atPath: sourceURL.path) {
                do {
                    try fileManager.moveItem(at: sourceURL, to: destURL)
                } catch {
                    throw DocumentError.renameFailed(error.localizedDescription)
                }
            }
            metadata.documents[index].folderID = nil
            metadata.documents[index].fileName = destinationFileName
        }

        if fileManager.fileExists(atPath: folderDir.path) {
            do {
                try fileManager.removeItem(at: folderDir)
            } catch {
                throw DocumentError.deleteFailed(error.localizedDescription)
            }
        }

        metadata.folders.removeAll { $0.id == folder.id }
        try saveMetadata(metadata)
    }
}
