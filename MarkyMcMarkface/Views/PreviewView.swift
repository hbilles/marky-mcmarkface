import SwiftUI
import MarkdownUI

struct PreviewView: View {
    let content: String
    let fontSize: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView {
            Markdown(content)
                .markdownTheme(customTheme)
                .textSelection(.enabled)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var customTheme: Theme {
        Theme()
            .text {
                ForegroundColor(colorScheme == .dark ? .white : .black)
                FontSize(fontSize)
            }
            .strong {
                FontWeight(.bold)
            }
            .emphasis {
                FontStyle(.italic)
            }
            .strikethrough {
                StrikethroughStyle(.single)
            }
            .link {
                ForegroundColor(.accentColor)
            }
            .heading1 { configuration in
                configuration.label
                    .markdownTextStyle {
                        FontWeight(.bold)
                        FontSize(fontSize * 2)
                        ForegroundColor(colorScheme == .dark ? .white : .black)
                    }
                    .markdownMargin(top: 24, bottom: 16)
            }
            .heading2 { configuration in
                configuration.label
                    .markdownTextStyle {
                        FontWeight(.bold)
                        FontSize(fontSize * 1.5)
                        ForegroundColor(colorScheme == .dark ? .white : .black)
                    }
                    .markdownMargin(top: 24, bottom: 16)
            }
            .heading3 { configuration in
                configuration.label
                    .markdownTextStyle {
                        FontWeight(.semibold)
                        FontSize(fontSize * 1.25)
                        ForegroundColor(colorScheme == .dark ? .white : .black)
                    }
                    .markdownMargin(top: 24, bottom: 16)
            }
            .heading4 { configuration in
                configuration.label
                    .markdownTextStyle {
                        FontWeight(.semibold)
                        FontSize(fontSize * 1.1)
                        ForegroundColor(colorScheme == .dark ? .white : .black)
                    }
                    .markdownMargin(top: 24, bottom: 16)
            }
            .heading5 { configuration in
                configuration.label
                    .markdownTextStyle {
                        FontWeight(.semibold)
                        FontSize(fontSize)
                        ForegroundColor(colorScheme == .dark ? .white : .black)
                    }
                    .markdownMargin(top: 24, bottom: 16)
            }
            .heading6 { configuration in
                configuration.label
                    .markdownTextStyle {
                        FontWeight(.semibold)
                        FontSize(fontSize * 0.85)
                        ForegroundColor(colorScheme == .dark ? .white : .black)
                    }
                    .markdownMargin(top: 24, bottom: 16)
            }
            .paragraph { configuration in
                configuration.label
                    .markdownMargin(top: 0, bottom: 16)
            }
            .code {
                FontFamilyVariant(.monospaced)
                FontSize(fontSize * 0.85)
                ForegroundColor(colorScheme == .dark ? Color(red: 1.0, green: 0.5, blue: 0.6) : Color(red: 0.8, green: 0.2, blue: 0.4))
                BackgroundColor(colorScheme == .dark ? Color(white: 0.2) : Color(white: 0.94))
            }
            .codeBlock { configuration in
                ScrollView(.horizontal, showsIndicators: false) {
                    configuration.label
                        .markdownTextStyle {
                            FontFamilyVariant(.monospaced)
                            FontSize(fontSize * 0.85)
                            ForegroundColor(colorScheme == .dark ? Color(white: 0.9) : Color(white: 0.1))
                        }
                        .padding(12)
                }
                .background(colorScheme == .dark ? Color(white: 0.15) : Color(white: 0.94))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .markdownMargin(top: 0, bottom: 16)
            }
            .blockquote { configuration in
                HStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.accentColor.opacity(0.6))
                        .frame(width: 4)

                    configuration.label
                        .markdownTextStyle {
                            ForegroundColor(.secondary)
                        }
                        .padding(.leading, 12)
                }
                .markdownMargin(top: 0, bottom: 16)
            }
            .listItem { configuration in
                configuration.label
                    .markdownMargin(top: 4, bottom: 4)
            }
            .taskListMarker { configuration in
                Image(systemName: configuration.isCompleted ? "checkmark.square.fill" : "square")
                    .foregroundColor(configuration.isCompleted ? .accentColor : .secondary)
            }
            .table { configuration in
                configuration.label
                    .markdownTableBorderStyle(.init(color: .secondary.opacity(0.3)))
                    .markdownMargin(top: 0, bottom: 16)
            }
            .tableCell { configuration in
                configuration.label
                    .markdownTextStyle {
                        ForegroundColor(colorScheme == .dark ? .white : .black)
                    }
                    .padding(8)
            }
            .thematicBreak {
                Divider()
                    .markdownMargin(top: 24, bottom: 24)
            }
    }
}

// MARK: - Simple Preview View

struct SimplePreviewView: View {
    let content: String
    let fontSize: CGFloat

    var body: some View {
        PreviewView(content: content, fontSize: fontSize)
    }
}

#Preview {
    SimplePreviewView(
        content: """
        # Hello World

        This is **bold** and *italic* text.

        ## Code Example

        ```swift
        let greeting = "Hello!"
        print(greeting)
        ```

        - Item 1
        - Item 2
        - [x] Completed task
        - [ ] Pending task

        | Column 1 | Column 2 |
        |----------|----------|
        | Cell 1   | Cell 2   |
        """,
        fontSize: 14
    )
}
