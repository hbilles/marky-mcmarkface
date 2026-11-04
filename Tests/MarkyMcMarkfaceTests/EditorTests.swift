import XCTest
import SwiftUI
@testable import MarkyMcMarkface

@MainActor
final class EditorTests: XCTestCase {
    static var longNote: String {
        (1...1191).map { "Line \($0): a reference with **bold**, *italic*, and `code`." }
            .joined(separator: "\n")
    }

    func testFullHighlightingBenchmark() {
        let editor = NativeEditorView(text: .constant(""), fontSize: 14, colorScheme: .light)
        let coordinator = editor.makeCoordinator()
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 550, height: 600))
        view.string = Self.longNote
        coordinator.applyHighlighting(to: view)
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<5 { coordinator.applyHighlighting(to: view) }
        print("HIGHLIGHT_BENCHMARK full_1191_lines_ms=\((CFAbsoluteTimeGetCurrent() - start) * 200)")
        XCTAssertEqual(view.string, Self.longNote)
    }

    func testSingleParagraphHighlightingBenchmark() {
        let (view, coordinator) = makeEditor(Self.longNote)
        let range = (view.string as NSString).range(of: "Line 600:")
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<5 { coordinator.applyHighlighting(to: view, range: range) }
        print("HIGHLIGHT_BENCHMARK paragraph_in_1191_lines_ms=\((CFAbsoluteTimeGetCurrent() - start) * 200)")
        XCTAssertLessThan(coordinator.lastHighlightedRange.length, 100)
        XCTAssertEqual(view.string, Self.longNote)
    }

    func testOrdinaryEditHighlightsOnlyChangedParagraphAndMatchesFullPass() async throws {
        let (view, coordinator) = makeEditor(Self.longNote)
        let range = (view.string as NSString).range(of: "Line 600:")
        view.textStorage!.replaceCharacters(in: range, with: "Changed 😀:")
        coordinator.textDidChange(Notification(name: NSText.didChangeNotification, object: view))
        try await Task.sleep(nanoseconds: 100_000_000)
        let (reference, referenceCoordinator) = makeEditor(view.string)
        XCTAssertLessThan(coordinator.lastHighlightedRange.length, 100)
        XCTAssertTrue(view.textStorage!.isEqual(to: reference.textStorage!))
        withExtendedLifetime(referenceCoordinator) {}
    }

    func testRemovingFenceRehighlightsFollowingLinesAsCode() async throws {
        let source = "Before\n```swift\n**inside** [link](url)\n```\n**after**\n"
        let (view, coordinator) = makeEditor(source)
        let closing = (source as NSString).range(of: "\n```\n")
        view.textStorage!.replaceCharacters(in: closing, with: "\n")
        coordinator.textDidChange(Notification(name: NSText.didChangeNotification, object: view))
        try await Task.sleep(nanoseconds: 100_000_000)
        let (reference, referenceCoordinator) = makeEditor(view.string)
        XCTAssertEqual(coordinator.lastHighlightedRange.length, (view.string as NSString).length)
        XCTAssertTrue(view.textStorage!.isEqual(to: reference.textStorage!))
        let after = (view.string as NSString).range(of: "after")
        let font = view.textStorage!.attribute(.font, at: after.location, effectiveRange: nil) as! NSFont
        XCTAssertFalse(font.fontDescriptor.symbolicTraits.contains(.bold))
        withExtendedLifetime(referenceCoordinator) {}
    }

    func testFenceScannerHandlesLongFencesTildesAndUnclosedBlocks() {
        let source = "😀\n````swift\n```\n````\nnormal\n~~~\n**still code**"
        let fences = MarkdownSyntaxRules.fencedCode(in: source)
        XCTAssertEqual(fences.blocks.count, 2)
        XCTAssertEqual(fences.lines.count, 3)
        XCTAssertEqual((source as NSString).substring(with: fences.blocks[0]), "````swift\n```\n````\n")
        XCTAssertEqual(NSMaxRange(fences.blocks[1]), (source as NSString).length)
    }

    func testDeletingFormattingRemovesOldAttributes() async throws {
        let (view, coordinator) = makeEditor("**bold**\nNext paragraph\n")
        view.textStorage!.replaceCharacters(in: NSRange(location: 0, length: 2), with: "")
        coordinator.textDidChange(Notification(name: NSText.didChangeNotification, object: view))
        try await Task.sleep(nanoseconds: 100_000_000)
        let font = view.textStorage!.attribute(.font, at: 0, effectiveRange: nil) as! NSFont
        XCTAssertFalse(font.fontDescriptor.symbolicTraits.contains(.bold))
    }

    func testPreviewCoalescesRapidEditsAndCancelsStaleUpdates() async throws {
        let model = MarkdownPreviewModel(source: "Initial", delay: 0.02)
        var rendered: [String] = []
        let subscription = model.$content.dropFirst().sink { rendered.append($0.renderPlainText()) }
        model.update("First")
        model.update("Second")
        model.update("**Latest**")
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(rendered, ["Latest"])
        model.update("Stale")
        model.cancelPendingUpdate()
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(model.source, "**Latest**")
        model.update("Reopened", immediately: true)
        XCTAssertEqual(model.source, "Reopened")
        withExtendedLifetime(subscription) {}
    }

    private func makeEditor(_ text: String) -> (NSTextView, NativeEditorView.Coordinator) {
        let editor = NativeEditorView(text: .constant(""), fontSize: 14, colorScheme: .light)
        let coordinator = editor.makeCoordinator()
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 550, height: 600))
        view.string = text
        view.delegate = coordinator
        view.textStorage?.delegate = coordinator
        coordinator.applyHighlighting(to: view)
        return (view, coordinator)
    }
}

@MainActor
final class ScrollSynchronizationTests: XCTestCase {
    func testScrollNotificationsSynchronizeBothDirectionsWithoutFeedback() {
        let editor = makeScrollView(height: 1200)
        let preview = makeScrollView(height: 2200)
        let sync = ScrollSynchronizer()
        sync.attach(editor, to: .editor)
        sync.attach(preview, to: .preview)
        sync.isEnabled = true

        editor.contentView.scroll(to: NSPoint(x: 0, y: 500))
        XCTAssertEqual(preview.contentView.bounds.minY, 1000, accuracy: 1)
        XCTAssertEqual(editor.contentView.bounds.minY, 500, accuracy: 1)
        preview.contentView.scroll(to: NSPoint(x: 0, y: 1500))
        XCTAssertEqual(editor.contentView.bounds.minY, 750, accuracy: 1)
        XCTAssertEqual(preview.contentView.bounds.minY, 1500, accuracy: 1)
    }

    func testDisabledAndDisconnectedPanesRemainIndependent() {
        let editor = makeScrollView(height: 1200)
        let preview = makeScrollView(height: 2200)
        let sync = ScrollSynchronizer()
        sync.attach(editor, to: .editor)
        sync.attach(preview, to: .preview)
        editor.contentView.scroll(to: NSPoint(x: 0, y: 500))
        XCTAssertEqual(preview.contentView.bounds.minY, 0)
        sync.isEnabled = true
        XCTAssertEqual(preview.contentView.bounds.minY, 1000, accuracy: 1)
        sync.disconnect()
        editor.contentView.scroll(to: NSPoint(x: 0, y: 750))
        XCTAssertEqual(preview.contentView.bounds.minY, 1000, accuracy: 1)
    }

    func testShortPaneDoesNotResetItsScrollablePartner() {
        let editor = makeScrollView(height: 100)
        let preview = makeScrollView(height: 2200)
        let sync = ScrollSynchronizer()
        sync.attach(editor, to: .editor)
        sync.attach(preview, to: .preview)
        preview.contentView.scroll(to: NSPoint(x: 0, y: 1000))
        sync.isEnabled = true
        sync.synchronize(from: .editor)
        XCTAssertEqual(preview.contentView.bounds.minY, 1000, accuracy: 1)
        XCTAssertTrue(editor.contentView.bounds.minY.isFinite)
    }

    func testContentResizeRealignsFollowerWithoutMovingLeader() async throws {
        let editor = makeScrollView(height: 1200)
        let preview = makeScrollView(height: 2200)
        let sync = ScrollSynchronizer()
        sync.attach(editor, to: .editor)
        sync.attach(preview, to: .preview)
        sync.isEnabled = true
        editor.contentView.scroll(to: NSPoint(x: 0, y: 500))
        preview.documentView!.setFrameSize(NSSize(width: 300, height: 4200))
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(editor.contentView.bounds.minY, 500, accuracy: 1)
        XCTAssertEqual(preview.contentView.bounds.minY, 2000, accuracy: 1)
    }

    func testReplacingPaneDetachesOldScrollNotifications() {
        let oldEditor = makeScrollView(height: 1200)
        let newEditor = makeScrollView(height: 1200)
        let preview = makeScrollView(height: 2200)
        let sync = ScrollSynchronizer()
        sync.attach(oldEditor, to: .editor)
        sync.attach(preview, to: .preview)
        sync.isEnabled = true
        sync.attach(newEditor, to: .editor)
        oldEditor.contentView.scroll(to: NSPoint(x: 0, y: 500))
        XCTAssertEqual(preview.contentView.bounds.minY, 0)
        newEditor.contentView.scroll(to: NSPoint(x: 0, y: 500))
        XCTAssertEqual(preview.contentView.bounds.minY, 1000, accuracy: 1)
    }

    func testNativePreviewHasScrollableContentAndTracksViewportWidth() async throws {
        let paragraph = String(repeating: "Paragraph text with some wrapping. ", count: 12)
        let model = MarkdownPreviewModel(source: (1...100).map { "## Heading \($0)\n\n\(paragraph)\n" }.joined())
        let preview = NativeMarkdownPreview(content: model.content, fontSize: 14, colorScheme: .light)
        let scroll = preview.makeScrollView()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 400),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = scroll
        window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 100_000_000)
        window.layoutIfNeeded()
        let document = try XCTUnwrap(scroll.documentView)
        let hosting = try XCTUnwrap(document as? NSHostingView<MarkdownPreviewContent>)
        XCTAssertEqual(hosting.rootView.contentWidth, scroll.contentView.bounds.width)
        XCTAssertTrue(document.isFlipped)
        XCTAssertEqual(scroll.contentView.bounds.minY, 0, accuracy: 1)
        XCTAssertGreaterThan(document.frame.height, scroll.contentView.bounds.height)
        XCTAssertEqual(document.frame.width, scroll.contentView.bounds.width, accuracy: 1)
        let bottom = document.frame.height - scroll.contentView.bounds.height
        scroll.contentView.scroll(to: NSPoint(x: 0, y: bottom))
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.minY, bottom, accuracy: 1)
        let oldHeight = document.frame.height
        window.setContentSize(NSSize(width: 350, height: 400))
        window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 100_000_000)
        window.layoutIfNeeded()
        XCTAssertEqual(hosting.rootView.contentWidth, 350)
        XCTAssertEqual(document.frame.width, 350, accuracy: 1)
        XCTAssertGreaterThan(document.frame.height, oldHeight)
    }

    private func makeScrollView(height: CGFloat) -> NSScrollView {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        scroll.documentView = FlippedDocumentView(frame: NSRect(x: 0, y: 0, width: 300, height: height))
        return scroll
    }
}

private final class FlippedDocumentView: NSView {
    override var isFlipped: Bool { true }
}
