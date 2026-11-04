import Foundation
import SwiftUI
import AppKit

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

enum SortOrder: String, CaseIterable, Identifiable {
    case title = "Name"
    case createdAt = "Date Created"
    case modifiedAt = "Date Modified"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .title: return "Name (A–Z)"
        case .createdAt: return "Date Created (Newest First)"
        case .modifiedAt: return "Date Modified (Newest First)"
        }
    }
}

enum NotebookScope: String, CaseIterable, Identifiable {
    case all = "All"
    case pinned = "Pinned"
    case recent = "Recent"
    var id: Self { self }
}

@MainActor
class AppState: ObservableObject {
    @Published var documents: [MarkdownDocument] = []
    @Published var folders: [Folder] = []
    @Published var selectedDocumentID: UUID? {
        didSet {
            guard oldValue != selectedDocumentID else { return }
            if let oldValue { persistDocument(id: oldValue) }
            selectedFolderID = selectedDocument?.folderID
            if let id = selectedDocumentID { recordVisit(id) }
            persistPreferences()
        }
    }
    @Published var selectedFolderID: UUID?
    @Published var viewMode: ViewMode = .split
    @Published var synchronizeScrolling = false
    @Published var fontSize: CGFloat = 14
    @Published var isShowingNewFolderDialog = false
    @Published var isQuickSwitcherPresented = false
    @Published var focusSearchRequest = 0
    @Published var notebookScope: NotebookScope = .all
    @Published var searchText: String = ""
    @Published var errorMessage: String?
    @Published var sortOrder: SortOrder = .title
    @Published private(set) var unsavedDocumentIDs: Set<UUID> = []
    @Published private(set) var pinnedDocumentIDs: Set<UUID> = []
    @Published private(set) var recentDocumentIDs: [UUID] = []
    @Published private(set) var collapsedFolderIDs: Set<UUID> = []
    @Published private(set) var navigationHistory: [UUID] = []
    @Published private(set) var historyIndex = -1

    private let documentManager: DocumentManager
    private let defaults: UserDefaults
    private var autoSaveWorkItems: [UUID: DispatchWorkItem] = [:]
    private let autoSaveDelay: TimeInterval
    private var isTraversingHistory = false

    static let minFontSize: CGFloat = 10
    static let maxFontSize: CGFloat = 32
    static let defaultFontSize: CGFloat = 14

    var selectedDocument: MarkdownDocument? {
        guard let id = selectedDocumentID else { return nil }
        return documents.first { $0.id == id }
    }

    var filteredDocuments: [MarkdownDocument] {
        let filtered: [MarkdownDocument]
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            filtered = documents
        } else {
            filtered = documents.filter { doc in
                matches(doc, query: searchText)
            }
        }
        return filtered.sorted(by: sortComparator)
    }

    private var sortComparator: (MarkdownDocument, MarkdownDocument) -> Bool {
        let order = sortOrder
        return { lhs, rhs in
            switch order {
            case .createdAt where lhs.createdAt != rhs.createdAt:
                return lhs.createdAt > rhs.createdAt
            case .modifiedAt where lhs.modifiedAt != rhs.modifiedAt:
                return lhs.modifiedAt > rhs.modifiedAt
            default:
                let comparison = lhs.title.localizedStandardCompare(rhs.title)
                if comparison != .orderedSame { return comparison == .orderedAscending }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        }
    }

    func documentsInFolder(_ folderID: UUID?) -> [MarkdownDocument] {
        filteredDocuments.filter { $0.folderID == folderID }
    }

    var rootDocuments: [MarkdownDocument] {
        documentsInFolder(nil)
    }

    init(documentManager: DocumentManager = .shared, defaults: UserDefaults = .standard,
         autoSaveDelay: TimeInterval = 1.0) {
        self.documentManager = documentManager
        self.defaults = defaults
        self.autoSaveDelay = autoSaveDelay
        restorePreferences()
        loadDocuments()
    }

    // MARK: - Preference Persistence

    private func restorePreferences() {
        pinnedDocumentIDs = Set((defaults.stringArray(forKey: "pinnedDocumentIDs") ?? []).compactMap(UUID.init(uuidString:)))
        recentDocumentIDs = (defaults.stringArray(forKey: "recentDocumentIDs") ?? []).compactMap(UUID.init(uuidString:))
        collapsedFolderIDs = Set((defaults.stringArray(forKey: "collapsedFolderIDs") ?? []).compactMap(UUID.init(uuidString:)))
        synchronizeScrolling = defaults.bool(forKey: "synchronizeScrolling")
        if let savedFontSize = defaults.object(forKey: "fontSize") as? CGFloat {
            fontSize = savedFontSize
        }
        if let savedViewMode = defaults.string(forKey: "viewMode"),
           let mode = ViewMode(rawValue: savedViewMode) {
            viewMode = mode
        }
        // The old sortOrder key was saved even when the user never chose a sort.
        // Start the notebook's new default at A–Z once, then remember new choices.
        if let savedSortOrder = defaults.string(forKey: "noteSortOrder"),
           let order = SortOrder(rawValue: savedSortOrder) {
            sortOrder = order
        }
        if let savedDocID = defaults.string(forKey: "selectedDocumentID"),
           let uuid = UUID(uuidString: savedDocID) {
            selectedDocumentID = uuid
        }
    }

    func persistPreferences() {
        defaults.set(pinnedDocumentIDs.map(\.uuidString).sorted(), forKey: "pinnedDocumentIDs")
        defaults.set(recentDocumentIDs.map(\.uuidString), forKey: "recentDocumentIDs")
        defaults.set(collapsedFolderIDs.map(\.uuidString).sorted(), forKey: "collapsedFolderIDs")
        defaults.set(synchronizeScrolling, forKey: "synchronizeScrolling")
        defaults.set(fontSize, forKey: "fontSize")
        defaults.set(viewMode.rawValue, forKey: "viewMode")
        defaults.set(sortOrder.rawValue, forKey: "noteSortOrder")
        if let docID = selectedDocumentID {
            defaults.set(docID.uuidString, forKey: "selectedDocumentID")
        } else {
            defaults.removeObject(forKey: "selectedDocumentID")
        }
    }

    // MARK: - Error Handling

    private func handleError(_ error: Error) {
        errorMessage = error.localizedDescription
    }

    // MARK: - Document Operations

    func loadDocuments() {
        folders = documentManager.loadFolders()
        documents = documentManager.loadDocuments()

        // If no documents exist, create a welcome document
        if documents.isEmpty {
            let welcomeDoc = MarkdownDocument.sampleDocument
            documents.append(welcomeDoc)
            unsavedDocumentIDs.insert(welcomeDoc.id)
            selectedDocumentID = welcomeDoc.id
            saveCurrentDocument()
        }

        // Select first document if none selected, or verify persisted selection still exists
        if selectedDocumentID == nil || !documents.contains(where: { $0.id == selectedDocumentID }) {
            selectedDocumentID = filteredDocuments.first?.id
        }
        pinnedDocumentIDs.formIntersection(Set(documents.map(\.id)))
        recentDocumentIDs = recentDocumentIDs.filter { id in documents.contains { $0.id == id } }
        collapsedFolderIDs.formIntersection(Set(folders.map(\.id)))
        selectedFolderID = selectedDocument?.folderID
        if let id = selectedDocumentID { recordVisit(id) }
        persistPreferences()
    }

    func createNewDocument(in folderID: UUID? = nil) {
        let newDoc = MarkdownDocument(folderID: folderID)
        do {
            try documentManager.saveDocument(newDoc)
            documents.append(newDoc)
            openDocument(newDoc.id)
        } catch {
            handleError(error)
        }
    }

    func createNewFolder(name: String = "New Folder") {
        let newFolder = Folder(name: name)
        do {
            try documentManager.saveFolder(newFolder)
            folders.append(newFolder)
            notebookScope = .all
            searchText = ""
            selectedFolderID = newFolder.id
        } catch {
            handleError(error)
        }
    }

    func saveCurrentDocument() {
        guard let id = selectedDocumentID else { return }
        persistDocument(id: id)
    }

    func updateDocumentContent(_ content: String) {
        guard let id = selectedDocumentID else { return }
        updateDocumentContent(content, for: id)
    }

    func updateDocumentContent(_ content: String, for id: UUID) {
        guard let index = documents.firstIndex(where: { $0.id == id }),
              documents[index].content != content else { return }
        documents[index].updateContent(content)
        unsavedDocumentIDs.insert(id)
        autoSaveWorkItems[id]?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.persistDocument(id: id)
        }
        autoSaveWorkItems[id] = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + autoSaveDelay, execute: workItem)
    }

    @discardableResult
    func saveDocument(id: UUID, content: String) -> Bool {
        guard documents.contains(where: { $0.id == id }) else { return false }
        updateDocumentContent(content, for: id)
        return persistDocument(id: id)
    }

    @discardableResult
    func savePendingDocuments() -> Bool {
        var allSaved = true
        for id in unsavedDocumentIDs {
            if !persistDocument(id: id) { allSaved = false }
        }
        return allSaved
    }

    @discardableResult
    private func persistDocument(id: UUID) -> Bool {
        autoSaveWorkItems.removeValue(forKey: id)?.cancel()
        guard unsavedDocumentIDs.contains(id) else { return true }
        guard let document = documents.first(where: { $0.id == id }) else { return false }
        do {
            try documentManager.saveDocument(document)
            unsavedDocumentIDs.remove(id)
            return true
        } catch {
            handleError(error)
            return false
        }
    }

    func renameDocument(_ id: UUID, to newTitle: String) {
        guard let index = documents.firstIndex(where: { $0.id == id }) else { return }
        let oldDoc = documents[index]
        do {
            try documentManager.renameDocument(oldDoc, to: newTitle)
            documents[index].rename(to: newTitle)
        } catch {
            handleError(error)
        }
    }

    func renameFolder(_ id: UUID, to newName: String) {
        guard let index = folders.firstIndex(where: { $0.id == id }) else { return }
        let oldFolder = folders[index]
        do {
            try documentManager.renameFolder(oldFolder, to: newName)
            folders[index].rename(to: newName)
        } catch {
            handleError(error)
        }
    }

    func deleteDocument(_ id: UUID) {
        guard let doc = documents.first(where: { $0.id == id }) else { return }
        do {
            try documentManager.deleteDocument(doc)
            autoSaveWorkItems.removeValue(forKey: id)?.cancel()
            unsavedDocumentIDs.remove(id)
            pinnedDocumentIDs.remove(id)
            recentDocumentIDs.removeAll { $0 == id }
            documents.removeAll { $0.id == id }
        } catch {
            handleError(error)
            return
        }

        if selectedDocumentID == id {
            selectedDocumentID = filteredDocuments.first?.id
        }
        persistPreferences()
    }

    func deleteFolder(_ id: UUID) {
        guard let folder = folders.first(where: { $0.id == id }) else { return }

        do {
            try documentManager.deleteFolder(folder)
            for i in documents.indices where documents[i].folderID == id {
                documents[i].folderID = nil
            }
            folders.removeAll { $0.id == id }
            collapsedFolderIDs.remove(id)
        } catch {
            handleError(error)
            return
        }

        if selectedFolderID == id {
            selectedFolderID = nil
        }
        persistPreferences()
    }

    func moveDocument(_ docID: UUID, to folderID: UUID?) {
        guard let index = documents.firstIndex(where: { $0.id == docID }) else { return }
        let oldFolderID = documents[index].folderID
        var movedDocument = documents[index]
        movedDocument.folderID = folderID
        do {
            try documentManager.moveDocument(movedDocument, from: oldFolderID, to: folderID)
            documents[index] = movedDocument
            if selectedDocumentID == docID { selectedFolderID = folderID }
            if let folderID { collapsedFolderIDs.remove(folderID) }
            persistPreferences()
        } catch {
            handleError(error)
        }
    }

    // MARK: - Notebook Navigation

    func focusNotebookSearch() {
        focusSearchRequest += 1
        NotificationCenter.default.post(name: .focusNotebookSearch, object: nil)
    }

    var notebookDocuments: [MarkdownDocument] {
        switch notebookScope {
        case .all: return filteredDocuments
        case .pinned: return filteredDocuments.filter { pinnedDocumentIDs.contains($0.id) }
        case .recent:
            let matching = Dictionary(uniqueKeysWithValues: filteredDocuments.map { ($0.id, $0) })
            return recentDocumentIDs.compactMap { matching[$0] }
        }
    }

    var sortedFolders: [Folder] {
        folders.sorted {
            let comparison = $0.name.localizedStandardCompare($1.name)
            return comparison == .orderedSame ? $0.id.uuidString < $1.id.uuidString : comparison == .orderedAscending
        }
    }

    func notebookName(for document: MarkdownDocument) -> String {
        folders.first { $0.id == document.folderID }?.name ?? "Unfiled notes"
    }

    func togglePin(_ id: UUID) {
        guard documents.contains(where: { $0.id == id }) else { return }
        if pinnedDocumentIDs.contains(id) { pinnedDocumentIDs.remove(id) }
        else { pinnedDocumentIDs.insert(id) }
        persistPreferences()
    }

    func setFolderExpanded(_ id: UUID, expanded: Bool) {
        if expanded { collapsedFolderIDs.remove(id) } else { collapsedFolderIDs.insert(id) }
        persistPreferences()
    }

    func openDocument(_ id: UUID) {
        guard let document = documents.first(where: { $0.id == id }) else { return }
        notebookScope = .all
        searchText = ""
        if let folderID = document.folderID { collapsedFolderIDs.remove(folderID) }
        selectedDocumentID = id
        selectedFolderID = document.folderID
        persistPreferences()
    }

    private func recordVisit(_ id: UUID) {
        guard documents.contains(where: { $0.id == id }) else { return }
        recentDocumentIDs.removeAll { $0 == id }
        recentDocumentIDs.insert(id, at: 0)
        recentDocumentIDs = Array(recentDocumentIDs.prefix(50))
        guard !isTraversingHistory else { return }
        if historyIndex >= 0, navigationHistory[historyIndex] == id { return }
        navigationHistory = Array(navigationHistory.prefix(historyIndex + 1))
        navigationHistory.append(id)
        navigationHistory = Array(navigationHistory.suffix(100))
        historyIndex = navigationHistory.count - 1
    }

    private func historyDestination(direction: Int) -> Int? {
        var index = historyIndex + direction
        while navigationHistory.indices.contains(index) {
            if documents.contains(where: { $0.id == navigationHistory[index] }) { return index }
            index += direction
        }
        return nil
    }

    var canNavigateBack: Bool { historyDestination(direction: -1) != nil }
    var canNavigateForward: Bool { historyDestination(direction: 1) != nil }

    func navigateHistory(direction: Int) {
        guard direction == -1 || direction == 1,
              let index = historyDestination(direction: direction) else { return }
        isTraversingHistory = true
        historyIndex = index
        openDocument(navigationHistory[index])
        isTraversingHistory = false
    }

    private func matches(_ document: MarkdownDocument, query: String) -> Bool {
        let fields = [document.title, notebookName(for: document), document.content]
        return query.split(whereSeparator: \.isWhitespace).allSatisfy { token in
            fields.contains { $0.range(of: String(token), options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    func quickSwitchResults(for query: String) -> [MarkdownDocument] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            let recent = recentDocumentIDs.compactMap { id in documents.first { $0.id == id } }
            let ids = Set(recent.map(\.id))
            return recent + documents.filter { !ids.contains($0.id) }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
        func rank(_ document: MarkdownDocument) -> Int {
            guard let range = document.title.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) else { return 3 }
            if range == (document.title.startIndex..<document.title.endIndex) { return 0 }
            return range.lowerBound == document.title.startIndex ? 1 : 2
        }
        return documents.filter { matches($0, query: query) }.sorted {
            if rank($0) != rank($1) { return rank($0) < rank($1) }
            let comparison = $0.title.localizedStandardCompare($1.title)
            return comparison == .orderedSame ? $0.id.uuidString < $1.id.uuidString : comparison == .orderedAscending
        }
    }

    func revealDocumentInFinder(_ document: MarkdownDocument) {
        NSWorkspace.shared.activateFileViewerSelecting([documentManager.documentURL(for: document, folders: folders)])
    }

    // MARK: - Font Size Controls

    func increaseFontSize() {
        fontSize = min(fontSize + 2, Self.maxFontSize)
        persistPreferences()
    }

    func decreaseFontSize() {
        fontSize = max(fontSize - 2, Self.minFontSize)
        persistPreferences()
    }

    func resetFontSize() {
        fontSize = Self.defaultFontSize
        persistPreferences()
    }
}
