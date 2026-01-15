import SwiftUI

struct MainEditorView: View {
    @EnvironmentObject var appState: AppState
    @State private var documentContent: String = ""
    @State private var lastSavedContent: String = ""

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            EditorToolbar()

            Divider()

            // Main content area
            if appState.selectedDocument != nil {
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
                .onChange(of: appState.selectedDocumentID) { _, newID in
                    loadDocument()
                }
                .onChange(of: documentContent) { _, newContent in
                    appState.updateDocumentContent(newContent)
                    autoSaveIfNeeded()
                }
                .onAppear {
                    loadDocument()
                }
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
        // Debounced auto-save
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if documentContent != lastSavedContent {
                appState.saveCurrentDocument()
                lastSavedContent = documentContent
            }
        }
    }
}

// MARK: - Editor Toolbar

struct EditorToolbar: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        HStack(spacing: 16) {
            // Document title
            if let doc = appState.selectedDocument {
                HStack(spacing: 4) {
                    Image(systemName: "doc.text")
                        .foregroundColor(.secondary)
                    Text(doc.title)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
            }

            Spacer()

            // View mode picker - using buttons for better control
            HStack(spacing: 2) {
                ForEach(ViewMode.allCases) { mode in
                    Button(action: { appState.viewMode = mode }) {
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
        VStack(spacing: 20) {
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
    }
}

#Preview {
    MainEditorView()
        .environmentObject(AppState())
        .frame(width: 600, height: 500)
}
