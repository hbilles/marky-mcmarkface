import Foundation

struct MarkdownDocument: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var content: String
    var folderID: UUID?
    var createdAt: Date
    var modifiedAt: Date

    init(id: UUID = UUID(), title: String = "Untitled", content: String = "", folderID: UUID? = nil) {
        self.id = id
        self.title = title
        self.content = content
        self.folderID = folderID
        self.createdAt = Date()
        self.modifiedAt = Date()
    }

    var fileName: String {
        let sanitized = title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: "\0", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let safeName = sanitized.isEmpty ? "Untitled" : sanitized
        return "\(safeName).md"
    }

    mutating func updateContent(_ newContent: String) {
        content = newContent
        modifiedAt = Date()
    }

    mutating func rename(to newTitle: String) {
        title = newTitle
        modifiedAt = Date()
    }

    func excerpt(matching query: String) -> String? {
        guard let token = query.split(whereSeparator: \.isWhitespace).first,
              let match = content.range(of: String(token), options: [.caseInsensitive, .diacriticInsensitive]) else { return nil }
        let start = content.index(match.lowerBound, offsetBy: -35, limitedBy: content.startIndex) ?? content.startIndex
        let end = content.index(match.upperBound, offsetBy: 85, limitedBy: content.endIndex) ?? content.endIndex
        return (start == content.startIndex ? "" : "…")
            + content[start..<end].replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            + (end == content.endIndex ? "" : "…")
    }
}

extension MarkdownDocument {
    static let sampleDocument = MarkdownDocument(
        title: "Welcome",
        content: """
        # Welcome to Marky McMarkface

        This is a **Markdown** editor and reader for macOS.

        ## Features

        - GitHub Flavored Markdown support
        - Syntax highlighting
        - Multiple view modes
        - Dark and light themes

        ### Code Example

        ```swift
        let greeting = "Hello, World!"
        print(greeting)
        ```

        ### Task List

        - [x] Create the app
        - [ ] Write documentation
        - [ ] Share with friends

        > Enjoy writing in Markdown!
        """
    )
}
