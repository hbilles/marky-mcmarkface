import SwiftUI
import MarkdownUI

@MainActor
final class MarkdownPreviewModel: ObservableObject {
    @Published private(set) var content: MarkdownContent
    private(set) var source: String
    private var pendingUpdate: DispatchWorkItem?
    private var revision = 0
    private let delay: TimeInterval

    init(source: String, delay: TimeInterval = 0.12) {
        self.source = source
        self.content = MarkdownContent(source)
        self.delay = delay
    }

    func update(_ source: String, immediately: Bool = false) {
        cancelPendingUpdate()
        guard source != self.source else { return }
        let revision = self.revision
        let update = DispatchWorkItem { [weak self] in
            guard let self, self.revision == revision else { return }
            self.source = source
            self.content = MarkdownContent(source)
            self.pendingUpdate = nil
        }
        if immediately { update.perform() }
        else {
            pendingUpdate = update
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: update)
        }
    }

    func cancelPendingUpdate() {
        revision += 1
        pendingUpdate?.cancel()
        pendingUpdate = nil
    }
}

struct PreviewView: View {
    let content: String
    let fontSize: CGFloat
    var onScrollViewReady: ((NSScrollView) -> Void)? = nil
    @StateObject private var model: MarkdownPreviewModel
    @Environment(\.colorScheme) private var colorScheme

    init(content: String, fontSize: CGFloat, onScrollViewReady: ((NSScrollView) -> Void)? = nil) {
        self.content = content
        self.fontSize = fontSize
        self.onScrollViewReady = onScrollViewReady
        _model = StateObject(wrappedValue: MarkdownPreviewModel(source: content))
    }

    var body: some View {
        NativeMarkdownPreview(content: model.content, fontSize: fontSize,
                              colorScheme: colorScheme, onScrollViewReady: onScrollViewReady)
            .onChange(of: content) { _, value in model.update(value) }
            .onAppear { model.update(content, immediately: true) }
            .onDisappear { model.cancelPendingUpdate() }
    }
}

struct NativeMarkdownPreview: NSViewRepresentable {
    let content: MarkdownContent
    let fontSize: CGFloat
    let colorScheme: ColorScheme
    var onScrollViewReady: ((NSScrollView) -> Void)? = nil

    func makeNSView(context: Context) -> NSScrollView {
        makeScrollView()
    }

    func makeScrollView() -> NSScrollView {
        let scrollView = MarkdownPreviewScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .textBackgroundColor
        let hosting = NSHostingView(rootView: previewContent)
        hosting.sizingOptions = [.intrinsicContentSize]
        hosting.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = hosting
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            hosting.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            hosting.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor)
        ])
        onScrollViewReady?(scrollView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let hosting = scrollView.documentView as? NSHostingView<MarkdownPreviewContent>,
              hosting.rootView.content != content || hosting.rootView.fontSize != fontSize
                || hosting.rootView.colorScheme != colorScheme else { return }
        var updated = previewContent
        updated.contentWidth = hosting.rootView.contentWidth
        hosting.rootView = updated
    }

    private var previewContent: MarkdownPreviewContent {
        MarkdownPreviewContent(content: content, fontSize: fontSize, colorScheme: colorScheme)
    }
}

final class MarkdownPreviewScrollView: NSScrollView {
    override func layout() {
        // Hosting views otherwise measure multiline text at its unconstrained
        // ideal width, then center the taller, wrapped content in a short frame.
        // Give SwiftUI the actual viewport width before it measures the height.
        if let hosting = documentView as? NSHostingView<MarkdownPreviewContent>,
           contentView.bounds.width > 0,
           hosting.rootView.contentWidth != contentView.bounds.width {
            var root = hosting.rootView
            root.contentWidth = contentView.bounds.width
            hosting.rootView = root
        }
        super.layout()
    }
}

struct MarkdownPreviewContent: View {
    let content: MarkdownContent
    let fontSize: CGFloat
    let colorScheme: ColorScheme
    var contentWidth: CGFloat? = nil

    var body: some View {
        Markdown(content)
            .markdownTheme(customTheme)
            .textSelection(.enabled)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(width: contentWidth, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.colorScheme, colorScheme)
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
    var onScrollViewReady: ((NSScrollView) -> Void)? = nil

    var body: some View {
        PreviewView(content: content, fontSize: fontSize, onScrollViewReady: onScrollViewReady)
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
