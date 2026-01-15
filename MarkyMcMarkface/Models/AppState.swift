import Foundation
import SwiftUI
import Combine

enum ViewMode: String, CaseIterable, Identifiable {
    case editorOnly = "Editor Only"
    case split = "Split View"
    case previewOnly = "Preview Only"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .editorOnly: return "square.and.pencil"
        case .split: return "rectangle.split.2x1"
        case .previewOnly: return "doc.richtext"
        }
    }
}

@MainActor
class AppState: ObservableObject {
    @Published var documents: [MarkdownDocument] = []
    @Published var folders: [Folder] = []
    @Published var selectedDocumentID: UUID?
    @Published var selectedFolderID: UUID?
    @Published var viewMode: ViewMode = .split
    @Published var fontSize: CGFloat = 14
    @Published var isShowingNewFolderDialog = false
    @Published var isShowingRenameDialog = false
    @Published var searchText: String = ""

    private let documentManager = DocumentManager.shared
    private var cancellables = Set<AnyCancellable>()

    static let minFontSize: CGFloat = 10
    static let maxFontSize: CGFloat = 32
    static let defaultFontSize: CGFloat = 14

    var selectedDocument: MarkdownDocument? {
        get {
            guard let id = selectedDocumentID else { return nil }
            return documents.first { $0.id == id }
        }
        set {
            if let doc = newValue, let index = documents.firstIndex(where: { $0.id == doc.id }) {
                documents[index] = doc
            }
        }
    }

    var filteredDocuments: [MarkdownDocument] {
        if searchText.isEmpty {
            return documents
        }
        return documents.filter { doc in
            doc.title.localizedCaseInsensitiveContains(searchText) ||
            doc.content.localizedCaseInsensitiveContains(searchText)
        }
    }

    func documentsInFolder(_ folderID: UUID?) -> [MarkdownDocument] {
        filteredDocuments.filter { $0.folderID == folderID }
    }

    var rootDocuments: [MarkdownDocument] {
        documentsInFolder(nil)
    }

    init() {
        loadDocuments()
    }

    func loadDocuments() {
        folders = documentManager.loadFolders()
        documents = documentManager.loadDocuments()

        // If no documents exist, create a welcome document
        if documents.isEmpty {
            let welcomeDoc = MarkdownDocument.sampleDocument
            documents.append(welcomeDoc)
            saveCurrentDocument()
        }

        // Select first document if none selected
        if selectedDocumentID == nil {
            selectedDocumentID = documents.first?.id
        }
    }

    func createNewDocument(in folderID: UUID? = nil) {
        let newDoc = MarkdownDocument(folderID: folderID ?? selectedFolderID)
        documents.append(newDoc)
        selectedDocumentID = newDoc.id
        documentManager.saveDocument(newDoc)
    }

    func createNewFolder() {
        let newFolder = Folder()
        folders.append(newFolder)
        selectedFolderID = newFolder.id
        documentManager.saveFolder(newFolder)
    }

    func saveCurrentDocument() {
        guard let doc = selectedDocument else { return }
        documentManager.saveDocument(doc)
    }

    func updateDocumentContent(_ content: String) {
        guard let id = selectedDocumentID,
              let index = documents.firstIndex(where: { $0.id == id }) else { return }
        documents[index].updateContent(content)
    }

    func renameDocument(_ id: UUID, to newTitle: String) {
        guard let index = documents.firstIndex(where: { $0.id == id }) else { return }
        let oldDoc = documents[index]
        documents[index].rename(to: newTitle)
        documentManager.renameDocument(oldDoc, to: newTitle)
    }

    func renameFolder(_ id: UUID, to newName: String) {
        guard let index = folders.firstIndex(where: { $0.id == id }) else { return }
        let oldFolder = folders[index]
        folders[index].rename(to: newName)
        documentManager.renameFolder(oldFolder, to: newName)
    }

    func deleteDocument(_ id: UUID) {
        guard let doc = documents.first(where: { $0.id == id }) else { return }
        documents.removeAll { $0.id == id }
        documentManager.deleteDocument(doc)

        if selectedDocumentID == id {
            selectedDocumentID = documents.first?.id
        }
    }

    func deleteFolder(_ id: UUID) {
        guard let folder = folders.first(where: { $0.id == id }) else { return }

        // Move documents from folder to root
        for i in documents.indices where documents[i].folderID == id {
            documents[i].folderID = nil
        }

        folders.removeAll { $0.id == id }
        documentManager.deleteFolder(folder)

        if selectedFolderID == id {
            selectedFolderID = nil
        }
    }

    func moveDocument(_ docID: UUID, to folderID: UUID?) {
        guard let index = documents.firstIndex(where: { $0.id == docID }) else { return }
        documents[index].folderID = folderID
        documentManager.saveDocument(documents[index])
    }

    // MARK: - Font Size Controls

    func increaseFontSize() {
        fontSize = min(fontSize + 2, Self.maxFontSize)
    }

    func decreaseFontSize() {
        fontSize = max(fontSize - 2, Self.minFontSize)
    }

    func resetFontSize() {
        fontSize = Self.defaultFontSize
    }
}
