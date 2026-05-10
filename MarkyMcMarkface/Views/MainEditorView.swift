import SwiftUI

struct MainEditorView: View {
    @EnvironmentObject var appState: AppState
    @State private var documentContent: String = ""
    @State private var lastSavedContent: String = ""
    @State private var autoSaveWorkItem: DispatchWorkItem?

    private var hasUnsavedChanges: Bool {
        documentContent != lastSavedContent
    }

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            EditorToolbar(hasUnsavedChanges: hasUnsavedChanges)

            Divider()

            // Main content area
            if appState.selectedDocument != nil {
                // Formatting toolbar (hidden in preview-only mode)
                if appState.viewMode != .previewOnly {
                    FormattingToolbar()
                    Divider()
                }

                Group {
                    switch appState.viewMode {
                    case .editorOnly:
                        SimpleEditorView(
                            text: $documentContent,
                            fontSize: appState.fontSize
                        )

                    case .split:
                        SplitEditorView(
                            text: $documentContent,
                            fontSize: appState.fontSize
                        )

                    case .previewOnly:
                        SimplePreviewView(
                            content: documentContent,
                            fontSize: appState.fontSize
                        )
                    }
                }
                .onChange(of: appState.selectedDocumentID) { oldID, _ in
                    savePendingDocument(id: oldID)
                    loadDocument()
                    appState.persistPreferences()
                }
                .onChange(of: documentContent) { _, newContent in
                    appState.updateDocumentContent(newContent)
                    autoSaveIfNeeded()
                }
                .onAppear {
                    loadDocument()
                }

                // Status bar
                StatusBar(content: documentContent)
            } else {
                EmptyStateView()
            }
        }
        .frame(minWidth: 400)
    }

    private func loadDocument() {
        if let doc = appState.selectedDocument {
            documentContent = doc.content
            lastSavedContent = doc.content
        }
    }

    private func autoSaveIfNeeded() {
        // Cancel any previously scheduled auto-save
        autoSaveWorkItem?.cancel()
        guard let documentID = appState.selectedDocumentID else { return }
        let contentToSave = documentContent
        let savedBaseline = lastSavedContent

        // Schedule a new debounced auto-save
        let workItem = DispatchWorkItem { [self, documentID, contentToSave, savedBaseline] in
            if contentToSave != savedBaseline {
                let didSave = appState.saveDocument(id: documentID, content: contentToSave)
                if didSave && appState.selectedDocumentID == documentID && documentContent == contentToSave {
                    lastSavedContent = contentToSave
                }
            }
        }
        autoSaveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: workItem)
    }

    private func savePendingDocument(id documentID: UUID?) {
        autoSaveWorkItem?.cancel()
        autoSaveWorkItem = nil
        guard let documentID else { return }
        if documentContent != lastSavedContent {
            if appState.saveDocument(id: documentID, content: documentContent) {
                lastSavedContent = documentContent
            }
        }
    }
}

// MARK: - Status Bar

struct StatusBar: View {
    let content: String

    private var wordCount: Int {
        let words = content.split { $0.isWhitespace || $0.isNewline }
        return words.count
    }

    private var characterCount: Int {
        content.count
    }

    private var lineCount: Int {
        content.isEmpty ? 0 : content.components(separatedBy: .newlines).count
    }

    var body: some View {
        Divider()
        HStack(spacing: 16) {
            Text("\(wordCount) words")
            Text("\(characterCount) characters")
            Text("\(lineCount) lines")
            Spacer()
        }
        .font(.system(size: 11).monospacedDigit())
        .foregroundColor(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Editor Toolbar

struct EditorToolbar: View {
    @EnvironmentObject var appState: AppState
    let hasUnsavedChanges: Bool

    var body: some View {
        HStack(spacing: 16) {
            // Document title with unsaved indicator
            if let doc = appState.selectedDocument {
                HStack(spacing: 4) {
                    Image(systemName: "doc.text")
                        .foregroundColor(.secondary)
                    Text(doc.title)
                        .fontWeight(.medium)
                        .lineLimit(1)
                    if hasUnsavedChanges {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 8, height: 8)
                            .help("Unsaved changes")
                    }
                }
            }

            Spacer()

            // View mode picker - using buttons for better control
            HStack(spacing: 2) {
                ForEach(ViewMode.allCases) { mode in
                    Button(action: {
                        appState.viewMode = mode
                        appState.persistPreferences()
                    }) {
                        Text(mode.rawValue)
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                    }
                    .buttonStyle(.plain)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(appState.viewMode == mode ? Color.accentColor : Color.clear)
                    )
                    .foregroundColor(appState.viewMode == mode ? .white : .primary)
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )

            Divider()
                .frame(height: 20)

            // Font size controls
            HStack(spacing: 6) {
                Button(action: { appState.decreaseFontSize() }) {
                    Image(systemName: "minus")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.bordered)
                .help("Decrease Font Size (⌘-)")

                Text("\(Int(appState.fontSize))")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundColor(.secondary)
                    .frame(width: 24)

                Button(action: { appState.increaseFontSize() }) {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.bordered)
                .help("Increase Font Size (⌘+)")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Empty State View

struct EmptyStateView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "doc.text")
                .font(.system(size: 64))
                .foregroundColor(.secondary)

            Text("No Document Selected")
                .font(.title2)
                .foregroundColor(.secondary)

            Text("Select a document from the sidebar or create a new one.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            Button("Create New Document") {
                appState.createNewDocument()
            }
            .buttonStyle(.borderedProminent)

            // Keyboard shortcuts hint
            VStack(alignment: .leading, spacing: 8) {
                Text("Keyboard Shortcuts")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundColor(.secondary)

                HStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 4) {
                        ShortcutHint(keys: "⌘N", action: "New Document")
                        ShortcutHint(keys: "⇧⌘N", action: "New Folder")
                        ShortcutHint(keys: "⌘S", action: "Save")
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        ShortcutHint(keys: "⌘1", action: "Editor Only")
                        ShortcutHint(keys: "⌘2", action: "Split View")
                        ShortcutHint(keys: "⌘3", action: "Preview Only")
                    }
                }
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }
}

// MARK: - Formatting Toolbar

struct FormattingToolbar: View {
    var body: some View {
        HStack(spacing: 2) {
            FormatButton(icon: "bold", tooltip: "Bold", action: .bold)
            FormatButton(icon: "italic", tooltip: "Italic", action: .italic)
            FormatButton(icon: "strikethrough", tooltip: "Strikethrough", action: .strikethrough)

            ToolbarDivider()

            FormatButton(icon: "number", tooltip: "Heading", action: .heading)
            FormatButton(icon: "text.quote", tooltip: "Blockquote", action: .quote)

            ToolbarDivider()

            FormatButton(icon: "chevron.left.forwardslash.chevron.right", tooltip: "Inline Code", action: .code)
            FormatButton(icon: "curlybraces", tooltip: "Code Block", action: .codeBlock)

            ToolbarDivider()

            FormatButton(icon: "link", tooltip: "Link", action: .link)
            FormatButton(icon: "list.bullet", tooltip: "Unordered List", action: .unorderedList)
            FormatButton(icon: "list.number", tooltip: "Ordered List", action: .orderedList)
            FormatButton(icon: "checklist", tooltip: "Task List", action: .taskList)

            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct FormatButton: View {
    let icon: String
    let tooltip: String
    let action: MarkdownFormatAction

    var body: some View {
        Button(action: {
            NotificationCenter.default.post(
                name: .markdownFormat,
                object: nil,
                userInfo: ["action": action.rawValue]
            )
        }) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .frame(width: 28, height: 24)
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }
}

private struct ToolbarDivider: View {
    var body: some View {
        Divider()
            .frame(height: 16)
            .padding(.horizontal, 4)
    }
}

// MARK: - Shortcut Hint

private struct ShortcutHint: View {
    let keys: String
    let action: String

    var body: some View {
        HStack(spacing: 8) {
            Text(keys)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.accentColor)
                .frame(width: 40, alignment: .trailing)
            Text(action)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }
}

#Preview {
    MainEditorView()
        .environmentObject(AppState())
        .frame(width: 600, height: 500)
}
