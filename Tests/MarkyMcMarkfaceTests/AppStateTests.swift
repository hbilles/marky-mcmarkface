import XCTest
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
}
