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
        XCTAssertEqual(manager.documentURL(for: document).lastPathComponent, "A-B- C- D.md")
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
        XCTAssertEqual(firstURL.lastPathComponent, "Same Name.md")
        XCTAssertEqual(secondURL.lastPathComponent, "Same Name 2.md")

        let loaded = manager.loadDocuments()
        XCTAssertEqual(Set(loaded.map(\.id)), [first.id, second.id])
        XCTAssertEqual(Set(loaded.map(\.content)), ["First", "Second"])
    }

    func testRenameUpdatesReadableFileNameAndPreservesContent() throws {
        let document = MarkdownDocument(title: "Original", content: "# Heading")
        try manager.saveDocument(document)
        let originalURL = manager.documentURL(for: document)
        XCTAssertEqual(originalURL.lastPathComponent, "Original.md")

        try manager.renameDocument(document, to: "Renamed / Document")

        var renamed = document
        renamed.rename(to: "Renamed / Document")
        let renamedURL = manager.documentURL(for: renamed)
        XCTAssertNotEqual(renamedURL, originalURL)
        XCTAssertEqual(renamedURL.lastPathComponent, "Renamed - Document.md")
        XCTAssertFalse(FileManager.default.fileExists(atPath: originalURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: renamedURL.path))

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
        XCTAssertEqual(
            Set(loaded.map { manager.documentURL(for: $0).lastPathComponent }),
            ["Collision.md", "Collision 2.md"]
        )
    }

    func testGeneratedUUIDBackedFileNameMigratesToReadableNameOnLoad() throws {
        let documentID = UUID()
        let generatedFileName = "Untitled-\(documentID.uuidString).md"
        try "Body".write(
            to: temporaryDirectory.appendingPathComponent(generatedFileName),
            atomically: true,
            encoding: .utf8
        )
        let metadata: [String: Any] = [
            "documents": [[
                "id": documentID.uuidString,
                "title": "A/B: C",
                "createdAt": 0,
                "modifiedAt": 0,
                "fileName": generatedFileName
            ]],
            "folders": []
        ]
        let data = try JSONSerialization.data(withJSONObject: metadata)
        try data.write(to: temporaryDirectory.appendingPathComponent(".metadata.json"))

        let loaded = manager.loadDocuments()

        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.title, "A/B: C")
        XCTAssertEqual(manager.documentURL(for: loaded[0]).lastPathComponent, "A-B- C.md")
        XCTAssertTrue(FileManager.default.fileExists(atPath: temporaryDirectory.appendingPathComponent("A-B- C.md").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: temporaryDirectory.appendingPathComponent(generatedFileName).path))
    }
}
