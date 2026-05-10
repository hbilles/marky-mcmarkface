import XCTest
@testable import MarkyMcMarkface

final class DocumentManagerTests: XCTestCase {
    private var temporaryDirectory: URL!
    private var manager: DocumentManager!

    override func setUpWithError() throws {
        try super.setUpWithError()
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MarkyMcMarkfaceTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        manager = DocumentManager(appDirectory: temporaryDirectory)
    }

    override func tearDownWithError() throws {
        if let temporaryDirectory {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
        manager = nil
        temporaryDirectory = nil
        try super.tearDownWithError()
    }

    func testSaveAndLoadDocumentWithPathSensitiveTitle() throws {
        let document = MarkdownDocument(
            title: "A/B: C\\ D",
            content: "Body",
            folderID: nil
        )

        try manager.saveDocument(document)

        let loaded = manager.loadDocuments()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.id, document.id)
        XCTAssertEqual(loaded.first?.title, "A/B: C\\ D")
        XCTAssertEqual(loaded.first?.content, "Body")
        XCTAssertTrue(FileManager.default.fileExists(atPath: manager.documentURL(for: document).path))
    }

    func testDuplicateTitlesAreStoredAsDistinctDocuments() throws {
        let first = MarkdownDocument(title: "Same Name", content: "First")
        let second = MarkdownDocument(title: "Same Name", content: "Second")

        try manager.saveDocument(first)
        try manager.saveDocument(second)

        let firstURL = manager.documentURL(for: first)
        let secondURL = manager.documentURL(for: second)
        XCTAssertNotEqual(firstURL, secondURL)

        let loaded = manager.loadDocuments()
        XCTAssertEqual(Set(loaded.map(\.id)), [first.id, second.id])
        XCTAssertEqual(Set(loaded.map(\.content)), ["First", "Second"])
    }

    func testRenamePreservesContentAndStoragePath() throws {
        let document = MarkdownDocument(title: "Original", content: "# Heading")
        try manager.saveDocument(document)
        let originalURL = manager.documentURL(for: document)

        try manager.renameDocument(document, to: "Renamed / Document")

        var renamed = document
        renamed.rename(to: "Renamed / Document")
        XCTAssertEqual(manager.documentURL(for: renamed), originalURL)

        let loaded = manager.loadDocuments()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.title, "Renamed / Document")
        XCTAssertEqual(loaded.first?.content, "# Heading")
    }

    func testDeletingFolderMovesDocumentsToRootWithoutTitleCollisionDataLoss() throws {
        let folder = Folder(name: "Notes")
        try manager.saveFolder(folder)

        let rootDocument = MarkdownDocument(title: "Collision", content: "Root")
        let folderDocument = MarkdownDocument(title: "Collision", content: "Folder", folderID: folder.id)

        try manager.saveDocument(rootDocument)
        try manager.saveDocument(folderDocument)
        try manager.deleteFolder(folder)

        let loaded = manager.loadDocuments()
        XCTAssertEqual(Set(loaded.map(\.id)), [rootDocument.id, folderDocument.id])
        XCTAssertEqual(Set(loaded.map(\.content)), ["Root", "Folder"])
        XCTAssertTrue(loaded.allSatisfy { $0.folderID == nil })
    }
}
