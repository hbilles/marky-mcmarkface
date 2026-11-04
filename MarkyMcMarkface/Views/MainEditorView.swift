import SwiftUI

struct MainEditorView: View {
    @EnvironmentObject var appState: AppState
    private var hasUnsavedChanges: Bool {
        guard let id = appState.selectedDocumentID else { return false }
        return appState.unsavedDocumentIDs.contains(id)
    }

    private func contentBinding(for document: MarkdownDocument) -> Binding<String> {
        Binding(
            get: { appState.documents.first(where: { $0.id == document.id })?.content ?? "" },
            set: { appState.updateDocumentContent($0, for: document.id) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            EditorToolbar(hasUnsavedChanges: hasUnsavedChanges)

            Divider()

            // Main content area
            if let document = appState.selectedDocument {
                // Formatting toolbar (hidden in preview-only mode)
                if appState.viewMode != .previewOnly {
                    FormattingToolbar()
                    Divider()
                }

                Group {
                    switch appState.viewMode {
                    case .editorOnly:
                        SimpleEditorView(
                            text: contentBinding(for: document),
                            fontSize: appState.fontSize
                        )

                    case .split:
                        SplitEditorView(
                            text: contentBinding(for: document),
                            fontSize: appState.fontSize,
                            synchronizeScrolling: $appState.synchronizeScrolling
                        )

                    case .previewOnly:
                        SimplePreviewView(
                            content: document.content,
                            fontSize: appState.fontSize
                        )
                    }
                }
                // A new native editor keeps the previous note's undo operations
                // from being replayed into this note.
                .id(document.id)
                // Status bar
                StatusBar(content: document.content)
            } else {
                EmptyStateView()
            }
        }
        .frame(minWidth: 400)
        .onChange(of: appState.synchronizeScrolling) { _, _ in appState.persistPreferences() }
        .onDisappear {
            appState.savePendingDocuments()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
            appState.savePendingDocuments()
        }
    }
}

// MARK: - Status Bar

struct StatusBar: View {
    @EnvironmentObject var appState: AppState
    let content: String
    private var hasUnsavedChanges: Bool {
        appState.selectedDocumentID.map { appState.unsavedDocumentIDs.contains($0) } ?? false
    }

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
            Label(hasUnsavedChanges ? "Unsaved changes" : "Saved", systemImage: hasUnsavedChanges ? "circle" : "checkmark.circle")
                .foregroundStyle(hasUnsavedChanges ? Color.orange : Color.secondary)
            Spacer()
            Text("\(wordCount) words")
            Text("\(lineCount) lines")
        }
        .help("\(characterCount) characters")
        .font(.system(size: 10).monospacedDigit())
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
    @State private var isRenaming = false
    @State private var titleDraft = ""

    var body: some View {
        HStack(spacing: 8) {
            Button { appState.navigateHistory(direction: -1) } label: { Image(systemName: "chevron.left") }
                .disabled(!appState.canNavigateBack).help("Back (⌘[)").accessibilityLabel("Back")
            Button { appState.navigateHistory(direction: 1) } label: { Image(systemName: "chevron.right") }
                .disabled(!appState.canNavigateForward).help("Forward (⌘])").accessibilityLabel("Forward")
            Divider().frame(height: 16).padding(.horizontal, 3)
            HStack(spacing: 6) {
                Text("Notes").foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.system(size: 8)).foregroundStyle(.tertiary)
                if let document = appState.selectedDocument {
                    if document.folderID != nil {
                        Text(appState.notebookName(for: document)).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: 100)
                        Image(systemName: "chevron.right").font(.system(size: 8)).foregroundStyle(.tertiary)
                    }
                    Button {
                        titleDraft = document.title
                        isRenaming = true
                    } label: {
                        Text(document.title).fontWeight(.medium).lineLimit(1)
                    }
                    .help("Rename note")
                    .accessibilityLabel("Rename \(document.title)")
                    .popover(isPresented: $isRenaming) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Note title").font(.headline)
                            RenameTextField(text: $titleDraft, onCommit: renameNote, onCancel: { isRenaming = false })
                                .frame(width: 270, height: 24)
                                .padding(7)
                                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                            HStack {
                                Spacer()
                                Button("Cancel") { isRenaming = false }
                                Button("Rename", action: renameNote)
                                    .buttonStyle(.borderedProminent)
                                    .disabled(titleDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        }.padding(16)
                    }
                    if hasUnsavedChanges { Circle().fill(Color.orange).frame(width: 5, height: 5).help("Unsaved changes") }
                } else {
                    Text("Your notebook").foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 12))
            .frame(maxWidth: .infinity, alignment: .leading)

            if let id = appState.selectedDocumentID {
                Button { appState.togglePin(id) } label: {
                    Image(systemName: appState.pinnedDocumentIDs.contains(id) ? "pin.fill" : "pin")
                        .foregroundStyle(appState.pinnedDocumentIDs.contains(id) ? NotebookTheme.accent : Color.secondary)
                }
                .help(appState.pinnedDocumentIDs.contains(id) ? "Unpin note (⇧⌘P)" : "Pin note (⇧⌘P)")
                .accessibilityLabel(appState.pinnedDocumentIDs.contains(id) ? "Unpin note" : "Pin note")
            }
            HStack(spacing: 2) {
                ForEach(ViewMode.allCases) { mode in
                    Button {
                        appState.viewMode = mode
                        appState.persistPreferences()
                    } label: {
                        Image(systemName: mode.icon).frame(width: 27, height: 24)
                            .foregroundStyle(appState.viewMode == mode ? NotebookTheme.accent : Color.secondary)
                            .background(appState.viewMode == mode ? NotebookTheme.accent.opacity(0.12) : .clear,
                                        in: RoundedRectangle(cornerRadius: 5))
                    }
                    .help(mode.rawValue)
                    .accessibilityLabel(mode.rawValue)
                    .accessibilityValue(appState.viewMode == mode ? "Selected" : "")
                }
            }
            .padding(2)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
            Menu {
                Text("Text size: \(Int(appState.fontSize)) pt")
                Divider()
                Button("Increase text size") { appState.increaseFontSize() }.disabled(appState.fontSize >= AppState.maxFontSize)
                Button("Decrease text size") { appState.decreaseFontSize() }.disabled(appState.fontSize <= AppState.minFontSize)
                Button("Reset text size") { appState.resetFontSize() }
            } label: { Text("Aa").font(.system(size: 13, weight: .medium)) }
            .menuStyle(.borderlessButton).fixedSize().help("Text size: \(Int(appState.fontSize)) pt")
            .accessibilityLabel("Text size")
        }
        .buttonStyle(.plain)
        .font(.system(size: 12))
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: appState.selectedDocumentID) { _, _ in isRenaming = false }
    }

    private func renameNote() {
        let name = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let id = appState.selectedDocumentID else { return }
        appState.renameDocument(id, to: name)
        isRenaming = false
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

            Text("Room for your next idea")
                .font(.title2)
                .foregroundColor(.secondary)

            Text("Choose a note, or start a new one in your notebook.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            Button("New note") {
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
                        ShortcutHint(keys: "⌘N", action: "New note")
                        ShortcutHint(keys: "⌘O", action: "Open a note")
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
