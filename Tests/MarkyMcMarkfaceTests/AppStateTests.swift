import XCTest
import SwiftUI
@testable import MarkyMcMarkface

@MainActor
final class AppStateTests: XCTestCase {
    private var temporaryDirectory: URL!
    private var manager: DocumentManager!
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUpWithError() throws {
        try super.setUpWithError()
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MarkyMcMarkfaceStateTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        manager = DocumentManager(appDirectory: temporaryDirectory)
        suiteName = "MarkyMcMarkfaceTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDownWithError() throws {
        if let suiteName {
            defaults?.removePersistentDomain(forName: suiteName)
        }
        if let temporaryDirectory {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
        defaults = nil
        suiteName = nil
        manager = nil
        temporaryDirectory = nil
        try super.tearDownWithError()
    }

    func testWelcomeDocumentIsPersistedOnFirstLaunch() {
        let state = AppState(documentManager: manager, defaults: defaults)

        XCTAssertEqual(state.documents.count, 1)
        XCTAssertEqual(state.documents.first?.title, "Welcome")

        let reloaded = manager.loadDocuments()
        XCTAssertEqual(reloaded.count, 1)
        XCTAssertEqual(reloaded.first?.id, state.documents.first?.id)
        XCTAssertEqual(reloaded.first?.title, "Welcome")
    }

    func testSavingByDocumentIDDoesNotDependOnCurrentSelection() {
        let state = AppState(documentManager: manager, defaults: defaults)
        guard let firstID = state.selectedDocumentID else {
            XCTFail("Expected welcome document to be selected")
            return
        }

        state.createNewDocument()
        let secondID = state.selectedDocumentID
        XCTAssertNotEqual(firstID, secondID)

        state.saveDocument(id: firstID, content: "Edited while another document is selected")

        let reloaded = manager.loadDocuments()
        let first = reloaded.first { $0.id == firstID }
        let second = reloaded.first { $0.id == secondID }
        XCTAssertEqual(first?.content, "Edited while another document is selected")
        XCTAssertEqual(second?.content, "")
    }

    func testNotesDefaultToNaturalAlphabeticalOrder() throws {
        for title in ["Project 10", "zebra", "Project 2", "apple"] {
            try manager.saveDocument(MarkdownDocument(title: title))
        }
        let state = AppState(documentManager: manager, defaults: defaults)

        XCTAssertEqual(state.sortOrder, .title)
        XCTAssertEqual(state.rootDocuments.map(\.title), ["apple", "Project 2", "Project 10", "zebra"])
    }

    func testReceivingUnchangedContentDoesNotMarkNoteModified() throws {
        let note = MarkdownDocument(title: "Read me", content: "Existing content")
        try manager.saveDocument(note)
        let state = AppState(documentManager: manager, defaults: defaults)
        state.selectedDocumentID = note.id

        state.updateDocumentContent(note.content)
        XCTAssertEqual(state.selectedDocument?.modifiedAt, note.modifiedAt)

        state.saveCurrentDocument()
        XCTAssertEqual(manager.loadDocuments().first?.modifiedAt, note.modifiedAt)
    }

    func testSavingUnchangedContentDoesNotAdvanceModificationDate() throws {
        let note = MarkdownDocument(title: "Read me", content: "Existing content")
        try manager.saveDocument(note)
        let state = AppState(documentManager: manager, defaults: defaults)

        XCTAssertTrue(state.saveDocument(id: note.id, content: note.content))
        XCTAssertEqual(state.documents.first?.modifiedAt, note.modifiedAt)
        XCTAssertEqual(manager.loadDocuments().first?.modifiedAt, note.modifiedAt)
    }

    func testOldAutomaticSortResetsToAlphabeticalButNewChoicesPersist() {
        defaults.set(SortOrder.modifiedAt.rawValue, forKey: "sortOrder")
        let state = AppState(documentManager: manager, defaults: defaults)
        XCTAssertEqual(state.sortOrder, .title)

        state.sortOrder = .createdAt
        state.persistPreferences()
        let reloaded = AppState(documentManager: manager, defaults: defaults)
        XCTAssertEqual(reloaded.sortOrder, .createdAt)
    }

    func testScrollSynchronizationIsOptInAndPreferencePersists() {
        let state = AppState(documentManager: manager, defaults: defaults)
        XCTAssertFalse(state.synchronizeScrolling)
        state.synchronizeScrolling = true
        state.persistPreferences()
        XCTAssertTrue(AppState(documentManager: manager, defaults: defaults).synchronizeScrolling)
    }

    func testBrowsingRecentlyModifiedNotesDoesNotReorderOrWriteThem() throws {
        let recording = RecordingDocumentManager(appDirectory: temporaryDirectory)
        var older = MarkdownDocument(title: "Alpha", content: "First body")
        older.modifiedAt = Date(timeIntervalSince1970: 100)
        var newer = MarkdownDocument(title: "Zulu", content: "Second body")
        newer.modifiedAt = Date(timeIntervalSince1970: 200)
        try recording.saveDocument(older)
        try recording.saveDocument(newer)
        let state = AppState(documentManager: recording, defaults: defaults)
        state.sortOrder = .modifiedAt
        let savesBeforeBrowsing = recording.saveCount

        for id in [older.id, newer.id, older.id, newer.id] {
            state.selectedDocumentID = id
            state.updateDocumentContent(state.selectedDocument!.content)
            state.saveCurrentDocument()
        }

        XCTAssertEqual(state.rootDocuments.map(\.id), [newer.id, older.id])
        XCTAssertEqual(recording.saveCount, savesBeforeBrowsing)
        XCTAssertTrue(state.unsavedDocumentIDs.isEmpty)
    }

    func testEqualSortValuesHaveStableOrderRegardlessOfInputOrder() {
        let state = AppState(documentManager: manager, defaults: defaults)
        var first = MarkdownDocument(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, title: "Same")
        var second = MarkdownDocument(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, title: "same")
        first.createdAt = Date(timeIntervalSince1970: 100)
        second.createdAt = first.createdAt
        first.modifiedAt = first.createdAt
        second.modifiedAt = first.createdAt

        for order in SortOrder.allCases {
            state.sortOrder = order
            state.documents = [second, first]
            let sortedIDs = state.rootDocuments.map(\.id)
            state.documents.reverse()
            XCTAssertEqual(state.rootDocuments.map(\.id), sortedIDs)
        }
    }

    func testSwitchingNotesFlushesPendingEditToItsOriginalDocument() throws {
        let first = MarkdownDocument(title: "Alpha", content: "Original A")
        let second = MarkdownDocument(title: "Beta", content: "Original B")
        try manager.saveDocument(first)
        try manager.saveDocument(second)
        let state = AppState(documentManager: manager, defaults: defaults, autoSaveDelay: 60)
        state.selectedDocumentID = first.id
        state.updateDocumentContent("Edited A")
        let editedAt = state.selectedDocument?.modifiedAt
        XCTAssertTrue(state.unsavedDocumentIDs.contains(first.id))

        state.selectedDocumentID = second.id

        let loaded = manager.loadDocuments()
        XCTAssertEqual(loaded.first { $0.id == first.id }?.content, "Edited A")
        XCTAssertEqual(loaded.first { $0.id == first.id }?.modifiedAt, editedAt)
        XCTAssertEqual(state.selectedDocument?.content, "Original B")
        XCTAssertTrue(state.unsavedDocumentIDs.isEmpty)
        XCTAssertEqual(state.rootDocuments.map(\.id), [first.id, second.id])
    }

    func testAutosaveDebouncesRapidEditsAndWritesLatestContentOnce() async throws {
        let recording = RecordingDocumentManager(appDirectory: temporaryDirectory)
        let state = AppState(documentManager: recording, defaults: defaults, autoSaveDelay: 0.02)
        let noteID = try XCTUnwrap(state.selectedDocumentID)
        let savesBeforeEditing = recording.saveCount
        let saved = expectation(description: "Latest content autosaved")
        recording.onSave = { document in
            XCTAssertEqual(document.id, noteID)
            XCTAssertEqual(document.content, "Third")
            saved.fulfill()
        }

        state.updateDocumentContent("First")
        state.updateDocumentContent("Second")
        state.updateDocumentContent("Third")
        await fulfillment(of: [saved], timeout: 2)

        XCTAssertEqual(recording.saveCount, savesBeforeEditing + 1)
        XCTAssertEqual(recording.loadDocuments().first?.content, "Third")
        XCTAssertTrue(state.unsavedDocumentIDs.isEmpty)
    }

    func testFailedSaveRetainsDraftAndPreventsQuitUntilRetrySucceeds() throws {
        let recording = RecordingDocumentManager(appDirectory: temporaryDirectory)
        let state = AppState(documentManager: recording, defaults: defaults, autoSaveDelay: 60)
        let noteID = try XCTUnwrap(state.selectedDocumentID)
        let delegate = AppDelegate()
        delegate.appState = state
        recording.shouldFail = true
        state.updateDocumentContent("Keep this unsaved draft")

        XCTAssertEqual(delegate.applicationShouldTerminate(.shared), .terminateCancel)
        XCTAssertEqual(state.selectedDocument?.content, "Keep this unsaved draft")
        XCTAssertTrue(state.unsavedDocumentIDs.contains(noteID))
        XCTAssertNotNil(state.errorMessage)

        recording.shouldFail = false
        XCTAssertEqual(delegate.applicationShouldTerminate(.shared), .terminateNow)
        XCTAssertEqual(recording.loadDocuments().first?.content, "Keep this unsaved draft")
        XCTAssertTrue(state.unsavedDocumentIDs.isEmpty)
    }

    func testDeletingNoteCancelsItsPendingSave() throws {
        let recording = RecordingDocumentManager(appDirectory: temporaryDirectory)
        let state = AppState(documentManager: recording, defaults: defaults, autoSaveDelay: 60)
        let id = try XCTUnwrap(state.selectedDocumentID)
        state.updateDocumentContent("This document will be deleted")

        state.deleteDocument(id)

        XCTAssertNil(state.selectedDocumentID)
        XCTAssertNil(defaults.string(forKey: "selectedDocumentID"))
        XCTAssertTrue(state.savePendingDocuments())
        XCTAssertTrue(recording.loadDocuments().isEmpty)
        XCTAssertTrue(state.unsavedDocumentIDs.isEmpty)
    }
}

private final class RecordingDocumentManager: DocumentManager {
    var saveCount = 0
    var shouldFail = false
    var onSave: ((MarkdownDocument) -> Void)?

    override func saveDocument(_ document: MarkdownDocument) throws {
        if shouldFail { throw DocumentError.saveFailed("Simulated write failure") }
        try super.saveDocument(document)
        saveCount += 1
        onSave?(document)
    }
}

@MainActor
final class EditorUndoTests: XCTestCase {
    func testNativeEditorsDoNotShareUndoActionsThroughTheirWindow() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 200),
                              styleMask: .borderless, backing: .buffered, defer: false)
        let first = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 200))
        let second = NSTextView(frame: NSRect(x: 200, y: 0, width: 200, height: 200))
        let editor = NativeEditorView(text: .constant(""), fontSize: 14, colorScheme: .light)
        let firstCoordinator = editor.makeCoordinator()
        let secondCoordinator = editor.makeCoordinator()
        first.delegate = firstCoordinator
        second.delegate = secondCoordinator
        first.allowsUndo = true
        second.allowsUndo = true
        window.contentView?.addSubview(first)
        window.contentView?.addSubview(second)
        window.makeFirstResponder(first)
        first.insertText("An edit in the first note", replacementRange: NSRange(location: 0, length: 0))
        first.breakUndoCoalescing()

        let firstUndo = try XCTUnwrap(first.undoManager)
        let secondUndo = try XCTUnwrap(second.undoManager)
        XCTAssertTrue(firstUndo.canUndo)
        XCTAssertFalse(firstUndo === secondUndo)

        window.makeFirstResponder(second)
        XCTAssertFalse(secondUndo.canUndo)
        secondUndo.undo()
        XCTAssertEqual(first.string, "An edit in the first note")
        XCTAssertEqual(second.string, "")

        window.makeFirstResponder(first)
        firstUndo.undo()
        XCTAssertEqual(first.string, "")
        withExtendedLifetime((firstCoordinator, secondCoordinator)) {}
    }
}
