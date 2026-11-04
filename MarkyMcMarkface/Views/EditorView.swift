import SwiftUI
import AppKit

// MARK: - Formatting Actions

enum MarkdownFormatAction: String {
    case bold, italic, heading, code, codeBlock, link, unorderedList, orderedList, taskList, quote, strikethrough
}

extension Notification.Name {
    static let markdownFormat = Notification.Name("markdownFormat")
}

// MARK: - Native macOS Text Editor with Syntax Highlighting

struct NativeEditorView: NSViewRepresentable {
    @Binding var text: String
    let fontSize: CGFloat
    let colorScheme: ColorScheme
    var onScrollViewReady: ((NSScrollView) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        guard let textView = scrollView.documentView as? NSTextView else {
            return scrollView
        }

        textView.delegate = context.coordinator
        textView.textStorage?.delegate = context.coordinator
        textView.isRichText = true
        textView.allowsUndo = true
        textView.backgroundColor = .textBackgroundColor
        textView.insertionPointColor = colorScheme == .dark ? .white : .textColor
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.textContainerInset = NSSize(width: 8, height: 8)

        // Enable line wrapping
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        // Store current font size in coordinator
        context.coordinator.currentFontSize = fontSize

        textView.string = text
        context.coordinator.activeTextView = textView
        context.coordinator.applyHighlighting(to: textView)
        onScrollViewReady?(scrollView)

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }

        // Check if font size changed
        let appearanceChanged = context.coordinator.parent.colorScheme != colorScheme
        let fontSizeChanged = context.coordinator.currentFontSize != fontSize
        context.coordinator.currentFontSize = fontSize
        context.coordinator.parent = self

        // Update text if it changed externally
        if textView.string != text {
            context.coordinator.isExternalUpdate = true
            context.coordinator.highlightWorkItem?.cancel()
            let selectedRanges = textView.selectedRanges
            textView.string = text

            // Clamp restored selection ranges to valid bounds of the new text
            let maxLength = text.utf16.count
            let clampedRanges = selectedRanges.compactMap { rangeValue -> NSValue? in
                let range = rangeValue.rangeValue
                let clampedLocation = min(range.location, maxLength)
                let clampedLength = min(range.length, maxLength - clampedLocation)
                return NSValue(range: NSRange(location: clampedLocation, length: clampedLength))
            }
            if !clampedRanges.isEmpty {
                textView.selectedRanges = clampedRanges
            }

            context.coordinator.isExternalUpdate = false
            context.coordinator.applyHighlighting(to: textView)
        } else if fontSizeChanged || appearanceChanged {
            // Font size changed, reapply all formatting
            context.coordinator.applyHighlighting(to: textView)
        }

        // Update colors for theme changes
        textView.insertionPointColor = colorScheme == .dark ? .white : .textColor
        textView.backgroundColor = .textBackgroundColor
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        coordinator.highlightWorkItem?.cancel()
        (scrollView.documentView as? NSTextView)?.textStorage?.delegate = nil
        (scrollView.documentView as? NSTextView)?.delegate = nil
    }

    class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
        var parent: NativeEditorView
        var currentFontSize: CGFloat = 14
        var isExternalUpdate = false
        var highlightWorkItem: DispatchWorkItem?
        weak var activeTextView: NSTextView?
        private var pendingHighlightRange: NSRange?
        private var requiresFullHighlight = false
        private var fenceLineRanges: [NSRange] = []
        private(set) var lastHighlightedRange = NSRange(location: 0, length: 0)
        private let editingUndoManager = UndoManager()
        private var formatObserver: NSObjectProtocol?

        func undoManager(for view: NSTextView) -> UndoManager? {
            // NSTextView otherwise uses the window's shared undo manager, whose
            // actions can outlive a note's editor or affect a different note.
            editingUndoManager
        }

        init(_ parent: NativeEditorView) {
            self.parent = parent
            self.currentFontSize = parent.fontSize
            super.init()
            formatObserver = NotificationCenter.default.addObserver(
                forName: .markdownFormat,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let self,
                      let textView = self.activeTextView,
                      let action = notification.userInfo?["action"] as? String,
                      let formatAction = MarkdownFormatAction(rawValue: action) else { return }
                self.applyFormat(formatAction, to: textView)
            }
        }

        deinit {
            if let observer = formatObserver {
                NotificationCenter.default.removeObserver(observer)
            }
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            guard !isExternalUpdate else { return }

            parent.text = textView.string

            scheduleHighlighting(for: textView)
        }

        func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                         range editedRange: NSRange, changeInLength delta: Int) {
            guard editedMask.contains(.editedCharacters), !isExternalUpdate else { return }
            let text = textStorage.string as NSString
            let range = NSIntersectionRange(editedRange, NSRange(location: 0, length: text.length))
            let paragraph = text.paragraphRange(for: range)
            let oldEnd = editedRange.location + max(0, editedRange.length - delta)
            let touchesFence = fenceLineRanges.contains {
                editedRange.location <= NSMaxRange($0) && oldEnd >= $0.location
            }
            let changedText = text.substring(with: paragraph)
            // Fence edits can change the meaning of every subsequent line. Multiple
            // coalesced edits may also shift previously recorded fence locations.
            requiresFullHighlight = requiresFullHighlight || touchesFence
                || changedText.contains("```") || changedText.contains("~~~")
                || (pendingHighlightRange != nil && !fenceLineRanges.isEmpty)
            if let pending = pendingHighlightRange {
                let end = min(text.length, max(NSMaxRange(pending) + max(0, delta), NSMaxRange(paragraph)))
                let start = min(pending.location, paragraph.location)
                pendingHighlightRange = NSRange(location: start, length: max(0, end - start))
            } else {
                pendingHighlightRange = paragraph
            }
        }

        private func scheduleHighlighting(for textView: NSTextView) {
            highlightWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak self, weak textView] in
                guard let self, let textView else { return }
                self.applyHighlighting(to: textView,
                    range: self.requiresFullHighlight ? nil : self.pendingHighlightRange)
            }
            highlightWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: workItem)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            if let textView = notification.object as? NSTextView {
                activeTextView = textView
            }
        }

        // MARK: - Formatting

        private func applyFormat(_ action: MarkdownFormatAction, to textView: NSTextView) {
            let selectedRange = textView.selectedRange()
            let text = textView.string as NSString
            let selectedText = text.substring(with: selectedRange)

            let replacement: String
            let cursorOffset: Int

            switch action {
            case .bold:
                if selectedText.isEmpty {
                    replacement = "**bold**"
                    cursorOffset = 2
                } else {
                    replacement = "**\(selectedText)**"
                    cursorOffset = replacement.count
                }
            case .italic:
                if selectedText.isEmpty {
                    replacement = "*italic*"
                    cursorOffset = 1
                } else {
                    replacement = "*\(selectedText)*"
                    cursorOffset = replacement.count
                }
            case .heading:
                if selectedText.isEmpty {
                    replacement = "## Heading"
                    cursorOffset = 3
                } else {
                    replacement = "## \(selectedText)"
                    cursorOffset = replacement.count
                }
            case .code:
                if selectedText.isEmpty {
                    replacement = "`code`"
                    cursorOffset = 1
                } else {
                    replacement = "`\(selectedText)`"
                    cursorOffset = replacement.count
                }
            case .codeBlock:
                if selectedText.isEmpty {
                    replacement = "```\n\n```"
                    cursorOffset = 4
                } else {
                    replacement = "```\n\(selectedText)\n```"
                    cursorOffset = replacement.count
                }
            case .link:
                if selectedText.isEmpty {
                    replacement = "[link text](url)"
                    cursorOffset = 1
                } else {
                    replacement = "[\(selectedText)](url)"
                    cursorOffset = replacement.count - 4
                }
            case .unorderedList:
                if selectedText.isEmpty {
                    replacement = "- "
                    cursorOffset = 2
                } else {
                    let lines = selectedText.components(separatedBy: .newlines)
                    replacement = lines.map { "- \($0)" }.joined(separator: "\n")
                    cursorOffset = replacement.count
                }
            case .orderedList:
                if selectedText.isEmpty {
                    replacement = "1. "
                    cursorOffset = 3
                } else {
                    let lines = selectedText.components(separatedBy: .newlines)
                    replacement = lines.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
                    cursorOffset = replacement.count
                }
            case .taskList:
                if selectedText.isEmpty {
                    replacement = "- [ ] "
                    cursorOffset = 6
                } else {
                    let lines = selectedText.components(separatedBy: .newlines)
                    replacement = lines.map { "- [ ] \($0)" }.joined(separator: "\n")
                    cursorOffset = replacement.count
                }
            case .quote:
                if selectedText.isEmpty {
                    replacement = "> "
                    cursorOffset = 2
                } else {
                    let lines = selectedText.components(separatedBy: .newlines)
                    replacement = lines.map { "> \($0)" }.joined(separator: "\n")
                    cursorOffset = replacement.count
                }
            case .strikethrough:
                if selectedText.isEmpty {
                    replacement = "~~text~~"
                    cursorOffset = 2
                } else {
                    replacement = "~~\(selectedText)~~"
                    cursorOffset = replacement.count
                }
            }

            textView.insertText(replacement, replacementRange: selectedRange)
            parent.text = textView.string

            // Place cursor appropriately
            let newCursorPosition = selectedRange.location + cursorOffset
            textView.setSelectedRange(NSRange(location: newCursorPosition, length: 0))

            scheduleHighlighting(for: textView)
        }

        func applyHighlighting(to textView: NSTextView, range requestedRange: NSRange? = nil) {
            highlightWorkItem?.cancel()
            highlightWorkItem = nil
            guard let storage = textView.textStorage else { return }
            let text = textView.string
            let fullRange = NSRange(location: 0, length: (text as NSString).length)
            let range = requestedRange.map { (text as NSString).paragraphRange(
                for: NSIntersectionRange($0, fullRange)) } ?? fullRange
            lastHighlightedRange = range
            pendingHighlightRange = nil
            requiresFullHighlight = false

            let baseAttributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: currentFontSize, weight: .regular),
                .foregroundColor: parent.colorScheme == .dark ? NSColor.white : NSColor.textColor
            ]
            textView.typingAttributes = baseAttributes
            guard fullRange.length > 0 else { fenceLineRanges = []; return }
            let selection = textView.selectedRanges
            let rules = MarkdownSyntaxRules.rules(for: parent.colorScheme, fontSize: currentFontSize)
            let fences = MarkdownSyntaxRules.fencedCode(in: text)
            fenceLineRanges = fences.lines
            storage.beginEditing()
            storage.setAttributes(baseAttributes, range: range)
            // Inline rules operate on whole changed paragraphs, so removing a
            // delimiter also clears the old attributes on that paragraph.
            for rule in rules.dropLast() {
                for match in rule.pattern.matches(in: text, range: range) {
                    storage.addAttributes(rule.attributes, range: match.range)
                }
            }
            for block in fences.blocks {
                let intersection = NSIntersectionRange(block, range)
                if intersection.length > 0 {
                    storage.setAttributes(rules.last!.attributes, range: intersection)
                }
            }
            storage.endEditing()
            textView.selectedRanges = selection
            if let layout = textView.layoutManager, let container = textView.textContainer {
                if requestedRange == nil {
                    // Fully lay out a newly loaded document or changed font to
                    // keep the long-document scrollbar and bottom text correct.
                    layout.ensureLayout(for: container)
                } else {
                    layout.ensureLayout(forBoundingRect: textView.visibleRect, in: container)
                }
            }
        }
    }
}

// MARK: - Markdown Syntax Rules

struct MarkdownSyntaxRules {
    struct Rule {
        let pattern: NSRegularExpression
        let attributes: [NSAttributedString.Key: Any]
    }

    static func fencedCode(in text: String) -> (blocks: [NSRange], lines: [NSRange]) {
        guard text.contains("```") || text.contains("~~~") else { return ([], []) }
        let source = text as NSString
        var blocks: [NSRange] = []
        var lines: [NSRange] = []
        var opening: (location: Int, marker: Character, count: Int)?
        var offset = 0
        while offset < source.length {
            let range = source.lineRange(for: NSRange(location: offset, length: 0))
            let line = source.substring(with: range)
            let indentation = line.prefix { $0 == " " }.count
            let trimmed = line.dropFirst(indentation)
            if indentation <= 3, let marker = trimmed.first, marker == "`" || marker == "~" {
                let count = trimmed.prefix { $0 == marker }.count
                let suffix = trimmed.dropFirst(count)
                if let start = opening {
                    if marker == start.marker, count >= start.count,
                       suffix.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        blocks.append(NSRange(location: start.location, length: NSMaxRange(range) - start.location))
                        lines.append(range)
                        opening = nil
                    }
                } else if count >= 3, marker != "`" || !suffix.contains("`") {
                    opening = (range.location, marker, count)
                    lines.append(range)
                }
            }
            offset = NSMaxRange(range)
        }
        if let start = opening {
            blocks.append(NSRange(location: start.location, length: source.length - start.location))
        }
        return (blocks, lines)
    }

    // MARK: - Pre-compiled regex patterns (cached as static lets)

    private static let headingPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "^#{1,6}\\s+.+$", options: .anchorsMatchLines)
    }()

    private static let boldPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "(\\*\\*|__).+?(\\1)", options: [])
    }()

    private static let italicPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "(?<!\\*)\\*(?!\\*).+?(?<!\\*)\\*(?!\\*)|(?<!_)_(?!_).+?(?<!_)_(?!_)", options: [])
    }()

    private static let inlineCodePattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "`[^`\\n]+`", options: [])
    }()

    private static let codeBlockPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "^`{3,}[^\\n]*$[\\s\\S]*?^`{3,}\\s*$", options: .anchorsMatchLines)
    }()

    private static let linkPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "\\[.+?\\]\\(.+?\\)", options: [])
    }()

    private static let imagePattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "!\\[.*?\\]\\(.+?\\)", options: [])
    }()

    private static let blockquotePattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "^>\\s+.+$", options: .anchorsMatchLines)
    }()

    private static let unorderedListPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "^\\s*[-*+]\\s+", options: .anchorsMatchLines)
    }()

    private static let orderedListPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "^\\s*\\d+\\.\\s+", options: .anchorsMatchLines)
    }()

    private static let taskListPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "^\\s*[-*+]\\s+\\[[ xX]\\]", options: .anchorsMatchLines)
    }()

    private static let strikethroughPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "~~.+?~~", options: [])
    }()

    static func rules(for colorScheme: ColorScheme, fontSize: CGFloat) -> [Rule] {
        let isDark = colorScheme == .dark
        let baseFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let boldFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .bold)
        let italicDescriptor = baseFont.fontDescriptor.withSymbolicTraits(.italic)
        let italicFont = NSFont(descriptor: italicDescriptor, size: fontSize) ?? baseFont

        // Colors
        let headingColor = isDark ? NSColor(red: 0.4, green: 0.7, blue: 1.0, alpha: 1.0) : NSColor(red: 0.0, green: 0.4, blue: 0.8, alpha: 1.0)
        let boldColor = isDark ? NSColor(red: 1.0, green: 0.6, blue: 0.4, alpha: 1.0) : NSColor(red: 0.6, green: 0.2, blue: 0.0, alpha: 1.0)
        let italicColor = isDark ? NSColor(red: 0.8, green: 0.6, blue: 0.9, alpha: 1.0) : NSColor(red: 0.5, green: 0.3, blue: 0.6, alpha: 1.0)
        let codeColor = isDark ? NSColor(red: 1.0, green: 0.5, blue: 0.6, alpha: 1.0) : NSColor(red: 0.8, green: 0.2, blue: 0.4, alpha: 1.0)
        let linkColor = isDark ? NSColor(red: 0.4, green: 0.8, blue: 1.0, alpha: 1.0) : NSColor(red: 0.0, green: 0.5, blue: 0.7, alpha: 1.0)
        let blockquoteColor = isDark ? NSColor(red: 0.6, green: 0.6, blue: 0.6, alpha: 1.0) : NSColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1.0)
        let listColor = isDark ? NSColor(red: 1.0, green: 0.7, blue: 0.3, alpha: 1.0) : NSColor(red: 0.7, green: 0.4, blue: 0.0, alpha: 1.0)
        let taskColor = isDark ? NSColor(red: 0.4, green: 0.9, blue: 0.5, alpha: 1.0) : NSColor(red: 0.2, green: 0.6, blue: 0.3, alpha: 1.0)

        return [
            // Headers
            Rule(pattern: headingPattern, attributes: [.foregroundColor: headingColor, .font: boldFont]),
            // Bold **text** or __text__
            Rule(pattern: boldPattern, attributes: [.foregroundColor: boldColor, .font: boldFont]),
            // Italic *text* or _text_
            Rule(pattern: italicPattern, attributes: [.foregroundColor: italicColor, .font: italicFont]),
            // Inline code `code`
            Rule(pattern: inlineCodePattern, attributes: [.foregroundColor: codeColor, .font: baseFont]),
            // Links [text](url)
            Rule(pattern: linkPattern, attributes: [.foregroundColor: linkColor, .underlineStyle: NSUnderlineStyle.single.rawValue]),
            // Images ![alt](url)
            Rule(pattern: imagePattern, attributes: [.foregroundColor: linkColor]),
            // Blockquotes
            Rule(pattern: blockquotePattern, attributes: [.foregroundColor: blockquoteColor]),
            // Unordered lists
            Rule(pattern: unorderedListPattern, attributes: [.foregroundColor: listColor]),
            // Ordered lists
            Rule(pattern: orderedListPattern, attributes: [.foregroundColor: listColor]),
            // Task lists
            Rule(pattern: taskListPattern, attributes: [.foregroundColor: taskColor]),
            // Strikethrough
            Rule(pattern: strikethroughPattern, attributes: [.strikethroughStyle: NSUnderlineStyle.single.rawValue, .foregroundColor: blockquoteColor]),
            // Code blocks ``` (applied last to override other formatting inside code blocks)
            Rule(pattern: codeBlockPattern, attributes: [.foregroundColor: codeColor, .font: baseFont]),
        ]
    }
}

// MARK: - Editor View Wrapper

struct SimpleEditorView: View {
    @Binding var text: String
    let fontSize: CGFloat
    var onScrollViewReady: ((NSScrollView) -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NativeEditorView(text: $text, fontSize: fontSize, colorScheme: colorScheme,
                         onScrollViewReady: onScrollViewReady)
            .background(Color(nsColor: .textBackgroundColor))
    }
}

#Preview {
    SimpleEditorView(
        text: .constant("# Hello World\n\nThis is **bold** and *italic* text.\n\n```swift\nlet x = 1\n```"),
        fontSize: 14
    )
}
