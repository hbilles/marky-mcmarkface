import SwiftUI
import AppKit
import HighlightedTextEditor

// MARK: - Markdown Syntax Highlighting Rules for GitHub Flavored Markdown

struct MarkdownHighlighting {

    // MARK: - Colors for Light Mode

    struct LightColors {
        static let heading = NSColor(red: 0.0, green: 0.4, blue: 0.8, alpha: 1.0)
        static let bold = NSColor(red: 0.6, green: 0.2, blue: 0.0, alpha: 1.0)
        static let italic = NSColor(red: 0.5, green: 0.3, blue: 0.6, alpha: 1.0)
        static let code = NSColor(red: 0.8, green: 0.2, blue: 0.4, alpha: 1.0)
        static let codeBlock = NSColor(red: 0.2, green: 0.5, blue: 0.3, alpha: 1.0)
        static let link = NSColor(red: 0.0, green: 0.5, blue: 0.7, alpha: 1.0)
        static let blockquote = NSColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1.0)
        static let listMarker = NSColor(red: 0.7, green: 0.4, blue: 0.0, alpha: 1.0)
        static let strikethrough = NSColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1.0)
        static let taskCheckbox = NSColor(red: 0.2, green: 0.6, blue: 0.3, alpha: 1.0)
        static let table = NSColor(red: 0.3, green: 0.4, blue: 0.5, alpha: 1.0)
        static let horizontalRule = NSColor(red: 0.6, green: 0.6, blue: 0.6, alpha: 1.0)
    }

    // MARK: - Colors for Dark Mode

    struct DarkColors {
        static let heading = NSColor(red: 0.4, green: 0.7, blue: 1.0, alpha: 1.0)
        static let bold = NSColor(red: 1.0, green: 0.6, blue: 0.4, alpha: 1.0)
        static let italic = NSColor(red: 0.8, green: 0.6, blue: 0.9, alpha: 1.0)
        static let code = NSColor(red: 1.0, green: 0.5, blue: 0.6, alpha: 1.0)
        static let codeBlock = NSColor(red: 0.5, green: 0.9, blue: 0.6, alpha: 1.0)
        static let link = NSColor(red: 0.4, green: 0.8, blue: 1.0, alpha: 1.0)
        static let blockquote = NSColor(red: 0.6, green: 0.6, blue: 0.6, alpha: 1.0)
        static let listMarker = NSColor(red: 1.0, green: 0.7, blue: 0.3, alpha: 1.0)
        static let strikethrough = NSColor(red: 0.6, green: 0.6, blue: 0.6, alpha: 1.0)
        static let taskCheckbox = NSColor(red: 0.4, green: 0.9, blue: 0.5, alpha: 1.0)
        static let table = NSColor(red: 0.5, green: 0.7, blue: 0.8, alpha: 1.0)
        static let horizontalRule = NSColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1.0)
    }

    // MARK: - Highlight Rules

    static func rules(for colorScheme: ColorScheme, fontSize: CGFloat) -> [HighlightRule] {
        let isDark = colorScheme == .dark
        let baseFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let boldFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .bold)

        return [
            // H1 - H6 Headers
            HighlightRule(
                pattern: headingPattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.heading : LightColors.heading),
                    TextFormattingRule(key: .font, value: boldFont)
                ]
            ),

            // Bold text **text** or __text__
            HighlightRule(
                pattern: boldPattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.bold : LightColors.bold),
                    TextFormattingRule(key: .font, value: boldFont)
                ]
            ),

            // Inline code `code`
            HighlightRule(
                pattern: inlineCodePattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.code : LightColors.code),
                    TextFormattingRule(key: .font, value: baseFont)
                ]
            ),

            // Code blocks ```
            HighlightRule(
                pattern: codeBlockPattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.codeBlock : LightColors.codeBlock),
                    TextFormattingRule(key: .font, value: baseFont)
                ]
            ),

            // Links [text](url)
            HighlightRule(
                pattern: linkPattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.link : LightColors.link),
                    TextFormattingRule(key: .underlineStyle, value: NSUnderlineStyle.single.rawValue)
                ]
            ),

            // Image ![alt](url)
            HighlightRule(
                pattern: imagePattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.link : LightColors.link)
                ]
            ),

            // Blockquotes > text
            HighlightRule(
                pattern: blockquotePattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.blockquote : LightColors.blockquote)
                ]
            ),

            // Unordered list markers - or * or +
            HighlightRule(
                pattern: unorderedListPattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.listMarker : LightColors.listMarker)
                ]
            ),

            // Ordered list markers 1. 2. etc
            HighlightRule(
                pattern: orderedListPattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.listMarker : LightColors.listMarker)
                ]
            ),

            // Task list checkboxes - [ ] or - [x]
            HighlightRule(
                pattern: taskListPattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.taskCheckbox : LightColors.taskCheckbox)
                ]
            ),

            // Horizontal rules --- or *** or ___
            HighlightRule(
                pattern: horizontalRulePattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.horizontalRule : LightColors.horizontalRule)
                ]
            ),

            // Table pipes |
            HighlightRule(
                pattern: tablePattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.table : LightColors.table)
                ]
            ),

            // Strikethrough ~~text~~
            HighlightRule(
                pattern: strikethroughPattern,
                formattingRules: [
                    TextFormattingRule(key: .foregroundColor, value: isDark ? DarkColors.strikethrough : LightColors.strikethrough),
                    TextFormattingRule(key: .strikethroughStyle, value: NSUnderlineStyle.single.rawValue)
                ]
            )
        ]
    }

    // MARK: - Regex Patterns (pre-compiled for performance)

    private static let headingPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "^#{1,6}\\s+.+$", options: .anchorsMatchLines)
    }()

    private static let boldPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "(\\*\\*|__).+?(\\1)", options: [])
    }()

    private static let inlineCodePattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "`[^`]+`", options: [])
    }()

    private static let codeBlockPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "```[\\s\\S]*?```", options: [])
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

    private static let horizontalRulePattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "^([-*_]){3,}\\s*$", options: .anchorsMatchLines)
    }()

    private static let tablePattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "\\|", options: [])
    }()

    private static let strikethroughPattern: NSRegularExpression = {
        try! NSRegularExpression(pattern: "~~.+?~~", options: [])
    }()
}
