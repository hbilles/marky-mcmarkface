import SwiftUI
import AppKit

// MARK: - Native macOS Text Editor with Syntax Highlighting

struct NativeEditorView: NSViewRepresentable {
    @Binding var text: String
    let fontSize: CGFloat
    let colorScheme: ColorScheme

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        guard let textView = scrollView.documentView as? NSTextView else {
            return scrollView
        }

        textView.delegate = context.coordinator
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
        context.coordinator.applyHighlighting(to: textView)

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }

        // Check if font size changed
        let fontSizeChanged = context.coordinator.currentFontSize != fontSize
        context.coordinator.currentFontSize = fontSize
        context.coordinator.parent = self

        // Update text if it changed externally
        if textView.string != text {
            let selectedRanges = textView.selectedRanges
            textView.string = text
            textView.selectedRanges = selectedRanges
            context.coordinator.applyHighlighting(to: textView)
        } else if fontSizeChanged {
            // Font size changed, reapply all formatting
            context.coordinator.applyHighlighting(to: textView)
        }

        // Update colors for theme changes
        textView.insertionPointColor = colorScheme == .dark ? .white : .textColor
        textView.backgroundColor = .textBackgroundColor
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NativeEditorView
        var currentFontSize: CGFloat = 14
        var isUpdating = false

        init(_ parent: NativeEditorView) {
            self.parent = parent
            self.currentFontSize = parent.fontSize
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            guard !isUpdating else { return }

            isUpdating = true
            parent.text = textView.string

            // Apply highlighting after a brief delay to avoid performance issues while typing
            DispatchQueue.main.async { [weak self] in
                self?.applyHighlighting(to: textView)
                self?.isUpdating = false
            }
        }

        func applyHighlighting(to textView: NSTextView) {
            let text = textView.string
            guard !text.isEmpty else { return }

            let fullRange = NSRange(location: 0, length: text.utf16.count)
            guard let textStorage = textView.textStorage else { return }

            // Preserve the selection
            let selectedRanges = textView.selectedRanges

            // Begin editing
            textStorage.beginEditing()

            // Reset to default style with current font size
            let defaultFont = NSFont.monospacedSystemFont(ofSize: currentFontSize, weight: .regular)
            let defaultColor = parent.colorScheme == .dark ? NSColor.white : NSColor.textColor

            textStorage.setAttributes([
                .font: defaultFont,
                .foregroundColor: defaultColor
            ], range: fullRange)

            // Apply highlighting rules
            let rules = MarkdownSyntaxRules.rules(for: parent.colorScheme, fontSize: currentFontSize)

            for rule in rules {
                let matches = rule.pattern.matches(in: text, options: [], range: fullRange)
                for match in matches {
                    textStorage.addAttributes(rule.attributes, range: match.range)
                }
            }

            // End editing
            textStorage.endEditing()

            // Restore selection
            textView.selectedRanges = selectedRanges
        }
    }
}

// MARK: - Markdown Syntax Rules

struct MarkdownSyntaxRules {
    struct Rule {
        let pattern: NSRegularExpression
        let attributes: [NSAttributedString.Key: Any]
    }

    static func rules(for colorScheme: ColorScheme, fontSize: CGFloat) -> [Rule] {
        let isDark = colorScheme == .dark
        let baseFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let boldFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .bold)

        // Colors
        let headingColor = isDark ? NSColor(red: 0.4, green: 0.7, blue: 1.0, alpha: 1.0) : NSColor(red: 0.0, green: 0.4, blue: 0.8, alpha: 1.0)
        let boldColor = isDark ? NSColor(red: 1.0, green: 0.6, blue: 0.4, alpha: 1.0) : NSColor(red: 0.6, green: 0.2, blue: 0.0, alpha: 1.0)
        let codeColor = isDark ? NSColor(red: 1.0, green: 0.5, blue: 0.6, alpha: 1.0) : NSColor(red: 0.8, green: 0.2, blue: 0.4, alpha: 1.0)
        let linkColor = isDark ? NSColor(red: 0.4, green: 0.8, blue: 1.0, alpha: 1.0) : NSColor(red: 0.0, green: 0.5, blue: 0.7, alpha: 1.0)
        let blockquoteColor = isDark ? NSColor(red: 0.6, green: 0.6, blue: 0.6, alpha: 1.0) : NSColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1.0)
        let listColor = isDark ? NSColor(red: 1.0, green: 0.7, blue: 0.3, alpha: 1.0) : NSColor(red: 0.7, green: 0.4, blue: 0.0, alpha: 1.0)
        let taskColor = isDark ? NSColor(red: 0.4, green: 0.9, blue: 0.5, alpha: 1.0) : NSColor(red: 0.2, green: 0.6, blue: 0.3, alpha: 1.0)

        return [
            // Headers
            Rule(
                pattern: try! NSRegularExpression(pattern: "^#{1,6}\\s+.+$", options: .anchorsMatchLines),
                attributes: [.foregroundColor: headingColor, .font: boldFont]
            ),
            // Bold **text** or __text__
            Rule(
                pattern: try! NSRegularExpression(pattern: "(\\*\\*|__).+?(\\1)", options: []),
                attributes: [.foregroundColor: boldColor, .font: boldFont]
            ),
            // Inline code `code`
            Rule(
                pattern: try! NSRegularExpression(pattern: "`[^`]+`", options: []),
                attributes: [.foregroundColor: codeColor, .font: baseFont]
            ),
            // Code blocks ```
            Rule(
                pattern: try! NSRegularExpression(pattern: "```[\\s\\S]*?```", options: []),
                attributes: [.foregroundColor: codeColor, .font: baseFont]
            ),
            // Links [text](url)
            Rule(
                pattern: try! NSRegularExpression(pattern: "\\[.+?\\]\\(.+?\\)", options: []),
                attributes: [.foregroundColor: linkColor, .underlineStyle: NSUnderlineStyle.single.rawValue]
            ),
            // Images ![alt](url)
            Rule(
                pattern: try! NSRegularExpression(pattern: "!\\[.*?\\]\\(.+?\\)", options: []),
                attributes: [.foregroundColor: linkColor]
            ),
            // Blockquotes
            Rule(
                pattern: try! NSRegularExpression(pattern: "^>\\s+.+$", options: .anchorsMatchLines),
                attributes: [.foregroundColor: blockquoteColor]
            ),
            // Unordered lists
            Rule(
                pattern: try! NSRegularExpression(pattern: "^\\s*[-*+]\\s+", options: .anchorsMatchLines),
                attributes: [.foregroundColor: listColor]
            ),
            // Ordered lists
            Rule(
                pattern: try! NSRegularExpression(pattern: "^\\s*\\d+\\.\\s+", options: .anchorsMatchLines),
                attributes: [.foregroundColor: listColor]
            ),
            // Task lists
            Rule(
                pattern: try! NSRegularExpression(pattern: "^\\s*[-*+]\\s+\\[[ xX]\\]", options: .anchorsMatchLines),
                attributes: [.foregroundColor: taskColor]
            ),
            // Strikethrough
            Rule(
                pattern: try! NSRegularExpression(pattern: "~~.+?~~", options: []),
                attributes: [.strikethroughStyle: NSUnderlineStyle.single.rawValue, .foregroundColor: blockquoteColor]
            )
        ]
    }
}

// MARK: - Editor View Wrapper

struct EditorView: View {
    @Binding var text: String
    let fontSize: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NativeEditorView(text: $text, fontSize: fontSize, colorScheme: colorScheme)
            .background(Color(nsColor: .textBackgroundColor))
    }
}

// MARK: - Simple Editor View

struct SimpleEditorView: View {
    @Binding var text: String
    let fontSize: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NativeEditorView(text: $text, fontSize: fontSize, colorScheme: colorScheme)
            .background(Color(nsColor: .textBackgroundColor))
    }
}

#Preview {
    SimpleEditorView(
        text: .constant("# Hello World\n\nThis is **bold** and *italic* text.\n\n```swift\nlet x = 1\n```"),
        fontSize: 14
    )
}
