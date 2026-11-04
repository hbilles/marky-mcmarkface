import XCTest
import SwiftUI
@testable import MarkyMcMarkface

@MainActor
final class NotebookNavigationTests: XCTestCase {
    private var directory: URL!
    private var manager: DocumentManager!
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("MarkyNavigation-\(UUID())")
        manager = DocumentManager(appDirectory: directory)
        suite = "MarkyNavigationTests.\(UUID())"
        defaults = UserDefaults(suiteName: suite)!
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        try FileManager.default.removeItem(at: directory)
    }

    func testPinsAndRecentVisitsPersistWithoutChangingNoteFilesOrDates() throws {
        let first = MarkdownDocument(title: "Alpha", content: "First")
        let second = MarkdownDocument(title: "Beta", content: "Second")
        try manager.saveDocument(first)
        try manager.saveDocument(second)
        let metadata = try Data(contentsOf: directory.appendingPathComponent(".metadata.json"))
        let state = makeState()
        state.openDocument(second.id)
        state.togglePin(first.id)
        state.notebookScope = .pinned
        XCTAssertEqual(state.notebookDocuments.map(\.id), [first.id])
        state.notebookScope = .recent
        XCTAssertEqual(state.notebookDocuments.map(\.id), [second.id, first.id])
        let restored = makeState()
        XCTAssertEqual(restored.pinnedDocumentIDs, [first.id])
        XCTAssertEqual(restored.recentDocumentIDs, [second.id, first.id])
        XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent(".metadata.json")), metadata)
        XCTAssertEqual(manager.loadDocuments().first { $0.id == first.id }?.modifiedAt, first.modifiedAt)
        XCTAssertEqual(manager.loadDocuments().first { $0.id == second.id }?.modifiedAt, second.modifiedAt)
    }

    func testSavingPinnedNoteKeepsPinAndRecentVisit() throws {
        let state = makeState()
        let id = try XCTUnwrap(state.selectedDocumentID)
        state.togglePin(id)
        state.updateDocumentContent("An edited pinned note")
        state.saveCurrentDocument()
        XCTAssertTrue(state.pinnedDocumentIDs.contains(id))
        XCTAssertEqual(state.recentDocumentIDs.first, id)
    }

    func testQuickSearchRanksTitlesAndFindsNotebookAndBodyAcrossWords() throws {
        let folder = Folder(name: "Projects")
        try manager.saveFolder(folder)
        let cafe = MarkdownDocument(title: "Café Ideas", content: "Build a tiny garden", folderID: folder.id)
        let exact = MarkdownDocument(title: "Garden", content: "A project")
        let prefix = MarkdownDocument(title: "Garden design", content: "Plants")
        for doc in [cafe, prefix, exact] { try manager.saveDocument(doc) }
        let state = makeState()
        XCTAssertEqual(state.quickSwitchResults(for: "garden").map(\.id), [exact.id, prefix.id, cafe.id])
        XCTAssertEqual(state.quickSwitchResults(for: "projects cafe").map(\.id), [cafe.id])
        state.searchText = "  projects tiny  "
        XCTAssertEqual(state.filteredDocuments.map(\.id), [cafe.id])
        state.searchText = "  "
        XCTAssertEqual(state.filteredDocuments.count, 3)
        XCTAssertTrue(state.quickSwitchResults(for: "missing phrase").isEmpty)
    }

    func testOpeningNoteRevealsItsNotebookAndClearsFilters() throws {
        let folder = Folder(name: "Ideas")
        try manager.saveFolder(folder)
        let doc = MarkdownDocument(title: "Nested", folderID: folder.id)
        try manager.saveDocument(doc)
        let state = makeState()
        state.setFolderExpanded(folder.id, expanded: false)
        state.notebookScope = .pinned
        state.searchText = "no match"
        state.openDocument(doc.id)
        XCTAssertEqual(state.selectedDocumentID, doc.id)
        XCTAssertEqual(state.selectedFolderID, folder.id)
        XCTAssertEqual(state.notebookScope, .all)
        XCTAssertTrue(state.searchText.isEmpty)
        XCTAssertFalse(state.collapsedFolderIDs.contains(folder.id))
    }

    func testHistorySupportsBackForwardAndBranchingWithoutChangingRecencyDates() throws {
        let notes = ["Alpha", "Beta", "Gamma", "Delta"].map { MarkdownDocument(title: $0) }
        for note in notes { try manager.saveDocument(note) }
        let state = makeState()
        state.openDocument(notes[1].id)
        state.openDocument(notes[2].id)
        state.navigateHistory(direction: -1)
        XCTAssertEqual(state.selectedDocumentID, notes[1].id)
        XCTAssertTrue(state.canNavigateForward)
        state.navigateHistory(direction: 1)
        XCTAssertEqual(state.selectedDocumentID, notes[2].id)
        state.navigateHistory(direction: -1)
        state.openDocument(notes[3].id)
        XCTAssertFalse(state.canNavigateForward)
        XCTAssertEqual(state.navigationHistory, [notes[0].id, notes[1].id, notes[3].id])
        for note in notes {
            XCTAssertEqual(manager.loadDocuments().first { $0.id == note.id }?.modifiedAt, note.modifiedAt)
        }
    }

    func testHistorySavesPendingEditsAndSkipsDeletedNotes() throws {
        let notes = ["Alpha", "Beta", "Gamma"].map { MarkdownDocument(title: $0, content: $0) }
        for note in notes { try manager.saveDocument(note) }
        let state = makeState()
        state.openDocument(notes[1].id)
        state.openDocument(notes[2].id)
        state.updateDocumentContent("Saved when navigating back")
        state.deleteDocument(notes[1].id)
        state.navigateHistory(direction: -1)
        XCTAssertEqual(state.selectedDocumentID, notes[0].id)
        XCTAssertEqual(manager.loadDocuments().first { $0.id == notes[2].id }?.content, "Saved when navigating back")
    }

    func testNewNoteUsesExplicitLocationAndSelectionUpdatesNotebookContext() throws {
        let folder = Folder(name: "Projects")
        try manager.saveFolder(folder)
        let nested = MarkdownDocument(title: "Nested", folderID: folder.id)
        let root = MarkdownDocument(title: "Root")
        try manager.saveDocument(nested)
        try manager.saveDocument(root)
        let state = makeState()
        state.openDocument(nested.id)
        state.createNewDocument(in: state.selectedFolderID)
        XCTAssertEqual(state.selectedDocument?.folderID, folder.id)
        state.openDocument(root.id)
        XCTAssertNil(state.selectedFolderID)
        state.openDocument(nested.id)
        state.createNewDocument()
        XCTAssertNil(state.selectedDocument?.folderID)
    }

    func testCollapsedNotebooksPersistAndDeletedPinsArePruned() throws {
        let folder = Folder(name: "Projects")
        try manager.saveFolder(folder)
        let note = MarkdownDocument(title: "Root")
        try manager.saveDocument(note)
        let state = makeState()
        state.setFolderExpanded(folder.id, expanded: false)
        state.togglePin(note.id)
        let restored = makeState()
        XCTAssertTrue(restored.collapsedFolderIDs.contains(folder.id))
        restored.deleteDocument(note.id)
        XCTAssertFalse(restored.pinnedDocumentIDs.contains(note.id))
        XCTAssertFalse(restored.recentDocumentIDs.contains(note.id))
        XCTAssertFalse(restored.canNavigateBack)
    }

    func testExcerptHandlesUnicodeAndMultilineContent() {
        let note = MarkdownDocument(content: "😀 Intro\n\nA café project worth keeping")
        XCTAssertEqual(note.excerpt(matching: "cafe"), "😀 Intro  A café project worth keeping")
        XCTAssertNil(note.excerpt(matching: "missing"))
        XCTAssertNil(note.excerpt(matching: ""))
    }

    func testHostedTestsUsePreferencesSeparateFromInteractiveLibrary() {
        let interactive = MarkyMcMarkfaceApp.testingPreferencesSuite(for: nil)
        let hosted = MarkyMcMarkfaceApp.testingPreferencesSuite(for: "/tmp/MarkyMcMarkface-XcodeTests")
        XCTAssertNotEqual(interactive, hosted)
        XCTAssertEqual(hosted, MarkyMcMarkfaceApp.testingPreferencesSuite(for: "/tmp/MarkyMcMarkface-XcodeTests"))
        XCTAssertNotEqual(hosted, MarkyMcMarkfaceApp.testingPreferencesSuite(for: "/tmp/AnotherLibrary"))
    }

    func testReopeningCurrentNoteRestoresItsNotebookContext() throws {
        let state = makeState()
        let id = try XCTUnwrap(state.selectedDocumentID)
        state.createNewFolder(name: "Another notebook")
        XCTAssertNotNil(state.selectedFolderID)
        state.openDocument(id)
        XCTAssertNil(state.selectedFolderID)
    }

    func testCreatingNotebookClearsFiltersSoItCanBeRevealed() {
        let state = makeState()
        state.notebookScope = .pinned
        state.searchText = "Nothing matches"
        state.createNewFolder(name: "Projects")
        XCTAssertEqual(state.notebookScope, .all)
        XCTAssertTrue(state.searchText.isEmpty)
        XCTAssertEqual(state.selectedFolderID, state.folders.first?.id)
        XCTAssertFalse(state.collapsedFolderIDs.contains(state.selectedFolderID!))
    }

    func testMountedSidebarPreservesExpansionAcrossFilterChanges() async throws {
        let folder = Folder(name: "Projects")
        try manager.saveFolder(folder)
        let note = MarkdownDocument(title: "Root")
        try manager.saveDocument(note)
        let state = makeState()
        state.togglePin(note.id)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 280, height: 600),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: SidebarView().environmentObject(state))
        window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 100_000_000)
        state.notebookScope = .pinned
        window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 100_000_000)
        state.notebookScope = .all
        window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertFalse(state.collapsedFolderIDs.contains(folder.id))
        state.setFolderExpanded(folder.id, expanded: false)
        state.notebookScope = .pinned
        window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 100_000_000)
        state.notebookScope = .all
        window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(state.collapsedFolderIDs.contains(folder.id))
        state.focusNotebookSearch()
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        let searchField = try XCTUnwrap(editor.delegate as? NSTextField)
        XCTAssertEqual(searchField.placeholderString, "Search notes")
        editor.insertText("gar", replacementRange: NSRange(location: NSNotFound, length: 0))
        try await Task.sleep(nanoseconds: 100_000_000)
        editor.insertText("den", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertEqual(state.searchText, "garden")
        XCTAssertEqual(state.documents.first?.content, note.content)
        XCTAssertTrue(state.unsavedDocumentIDs.isEmpty)
    }

    func testQuickSwitcherFocusesSearchWhenMounted() throws {
        let state = makeState()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 440),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: QuickSwitcherView().environmentObject(state))
        window.layoutIfNeeded()
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        let field = try XCTUnwrap(editor.delegate as? NSTextField)
        XCTAssertEqual(field.placeholderString, "Open a note…")
    }

    func testMovingSelectedNoteUpdatesContextAndKeepsItsPin() throws {
        let folder = Folder(name: "Projects")
        try manager.saveFolder(folder)
        let note = MarkdownDocument(title: "Plan", content: "Keep this content")
        try manager.saveDocument(note)
        let state = makeState()
        state.togglePin(note.id)
        state.setFolderExpanded(folder.id, expanded: false)
        state.moveDocument(note.id, to: folder.id)
        XCTAssertEqual(state.selectedFolderID, folder.id)
        XCTAssertFalse(state.collapsedFolderIDs.contains(folder.id))
        XCTAssertTrue(state.pinnedDocumentIDs.contains(note.id))
        let moved = try XCTUnwrap(manager.loadDocuments().first { $0.id == note.id })
        XCTAssertEqual(moved.folderID, folder.id)
        XCTAssertEqual(moved.content, note.content)
        state.moveDocument(note.id, to: nil)
        XCTAssertNil(state.selectedFolderID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.appendingPathComponent("Plan.md").path))
    }

    private func makeState() -> AppState {
        AppState(documentManager: manager, defaults: defaults, autoSaveDelay: 60)
    }
}
