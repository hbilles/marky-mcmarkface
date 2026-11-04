import SwiftUI
import AppKit

struct SidebarView: View {
    @EnvironmentObject var appState: AppState
    @State private var isShowingNewFolderDialog = false
    @State private var newFolderName = ""
    @State private var editingItemID: UUID?
    @State private var editingName = ""
    @State private var itemToDelete: DeletableItem?

    enum DeletableItem: Identifiable {
        case document(UUID)
        case folder(UUID)

        var id: UUID {
            switch self {
            case .document(let id): return id
            case .folder(let id): return id
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("Search", text: $appState.searchText)
                    .textFieldStyle(.plain)
                if !appState.searchText.isEmpty {
                    Button(action: { appState.searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(8)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            // File list
            List(selection: $appState.selectedDocumentID) {
                // Root documents section
                Section("Documents") {
                    ForEach(appState.rootDocuments) { doc in
                        DocumentRow(
                            document: doc,
                            isEditing: editingItemID == doc.id,
                            editingName: $editingName,
                            onCommitRename: { commitRename(doc.id) },
                            onCancelRename: { cancelRename() }
                        )
                        .tag(doc.id)
                        .contextMenu {
                            documentContextMenu(for: doc)
                        }
                    }
                }

                // Folders sections
                ForEach(appState.folders) { folder in
                    Section {
                        ForEach(appState.documentsInFolder(folder.id)) { doc in
                            DocumentRow(
                                document: doc,
                                isEditing: editingItemID == doc.id,
                                editingName: $editingName,
                                onCommitRename: { commitRename(doc.id) },
                                onCancelRename: { cancelRename() }
                            )
                            .tag(doc.id)
                            .contextMenu {
                                documentContextMenu(for: doc)
                            }
                        }
                    } header: {
                        FolderHeader(
                            folder: folder,
                            isEditing: editingItemID == folder.id,
                            editingName: $editingName,
                            onCommitRename: { commitFolderRename(folder.id) },
                            onCancelRename: { cancelRename() }
                        )
                        .contextMenu {
                            folderContextMenu(for: folder)
                        }
                    }
                }
            }
            .listStyle(.sidebar)

            Divider()

            // Bottom toolbar
            HStack {
                Button(action: { appState.createNewDocument() }) {
                    Image(systemName: "doc.badge.plus")
                }
                .buttonStyle(.plain)
                .help("New Document (⌘N)")

                Button(action: { isShowingNewFolderDialog = true }) {
                    Image(systemName: "folder.badge.plus")
                }
                .buttonStyle(.plain)
                .help("New Folder (⇧⌘N)")

                Spacer()

                Menu {
                    ForEach(SortOrder.allCases) { order in
                        Button(action: {
                            appState.sortOrder = order
                            appState.persistPreferences()
                        }) {
                            HStack {
                                Text(order.label)
                                if appState.sortOrder == order {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Label(appState.sortOrder.label, systemImage: "arrow.up.arrow.down")
                        .font(.caption)
                }
                .menuStyle(.borderlessButton)
                .help("Sort Documents")
                .accessibilityLabel("Sort documents")
            }
            .padding(8)
        }
        .sheet(isPresented: $isShowingNewFolderDialog) {
            NewFolderDialog(
                folderName: $newFolderName,
                isPresented: $isShowingNewFolderDialog
            ) {
                if !newFolderName.isEmpty {
                    appState.createNewFolder(name: newFolderName)
                }
                newFolderName = ""
            }
        }
        .alert("Delete Item", isPresented: .init(
            get: { itemToDelete != nil },
            set: { if !$0 { itemToDelete = nil } }
        )) {
            Button("Cancel", role: .cancel) {
                itemToDelete = nil
            }
            Button("Delete", role: .destructive) {
                if let item = itemToDelete {
                    switch item {
                    case .document(let id):
                        appState.deleteDocument(id)
                    case .folder(let id):
                        appState.deleteFolder(id)
                    }
                }
                itemToDelete = nil
            }
        } message: {
            Text("Are you sure you want to delete this item? This action cannot be undone.")
        }
    }

    // MARK: - Context Menus

    @ViewBuilder
    private func documentContextMenu(for doc: MarkdownDocument) -> some View {
        Button("Rename") {
            startRename(doc.id, currentName: doc.title)
        }

        Menu("Move to") {
            Button("Root") {
                appState.moveDocument(doc.id, to: nil)
            }
            Divider()
            ForEach(appState.folders) { folder in
                Button(folder.name) {
                    appState.moveDocument(doc.id, to: folder.id)
                }
            }
        }

        Button("Reveal in Finder") {
            revealInFinder(doc)
        }

        Divider()

        Button("Delete", role: .destructive) {
            itemToDelete = .document(doc.id)
        }
    }

    @ViewBuilder
    private func folderContextMenu(for folder: Folder) -> some View {
        Button("New Document in Folder") {
            appState.createNewDocument(in: folder.id)
        }

        Button("Rename") {
            startRename(folder.id, currentName: folder.name)
        }

        Divider()

        Button("Delete Folder", role: .destructive) {
            itemToDelete = .folder(folder.id)
        }
    }

    // MARK: - Rename Actions

    private func startRename(_ id: UUID, currentName: String) {
        editingItemID = id
        editingName = currentName
    }

    private func commitRename(_ id: UUID) {
        guard !editingName.isEmpty else {
            cancelRename()
            return
        }
        appState.renameDocument(id, to: editingName)
        cancelRename()
    }

    private func commitFolderRename(_ id: UUID) {
        guard !editingName.isEmpty else {
            cancelRename()
            return
        }
        appState.renameFolder(id, to: editingName)
        cancelRename()
    }

    private func cancelRename() {
        editingItemID = nil
        editingName = ""
    }

    private func revealInFinder(_ doc: MarkdownDocument) {
        let manager = DocumentManager.shared
        let fileURL = manager.documentURL(for: doc, folders: appState.folders)
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
    }
}

// MARK: - Document Row

struct DocumentRow: View {
    let document: MarkdownDocument
    let isEditing: Bool
    @Binding var editingName: String
    let onCommitRename: () -> Void
    let onCancelRename: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "doc.text")
                .foregroundColor(.accentColor)

            if isEditing {
                RenameTextField(
                    text: $editingName,
                    onCommit: onCommitRename,
                    onCancel: onCancelRename
                )
                    .frame(height: 20)
                    .padding(4)
                    .background(Color(nsColor: .textBackgroundColor))
                    .cornerRadius(4)
            } else {
                Text(document.title)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Folder Header

struct FolderHeader: View {
    let folder: Folder
    let isEditing: Bool
    @Binding var editingName: String
    let onCommitRename: () -> Void
    let onCancelRename: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "folder.fill")
                .foregroundColor(.orange)

            if isEditing {
                RenameTextField(
                    text: $editingName,
                    onCommit: onCommitRename,
                    onCancel: onCancelRename
                )
                    .frame(height: 20)
                    .padding(4)
                    .background(Color(nsColor: .textBackgroundColor))
                    .cornerRadius(4)
            } else {
                Text(folder.name)
                    .fontWeight(.medium)
            }
        }
    }
}

// MARK: - New Folder Dialog

struct NewFolderDialog: View {
    @Binding var folderName: String
    @Binding var isPresented: Bool
    let onCreate: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Text("New Folder")
                .font(.headline)

            TextField("Folder name", text: $folderName)
                .textFieldStyle(.roundedBorder)
                .frame(width: 250)

            HStack {
                Button("Cancel") {
                    folderName = ""
                    isPresented = false
                }
                .keyboardShortcut(.cancelAction)

                Button("Create") {
                    onCreate()
                    isPresented = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(folderName.isEmpty)
            }
        }
        .padding(24)
    }
}

// MARK: - Rename Text Field

private struct RenameTextField: NSViewRepresentable {
    @Binding var text: String
    let onCommit: () -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> NSTextField {
        let textField = SelectAllTextField()
        textField.delegate = context.coordinator
        textField.target = context.coordinator
        textField.action = #selector(Coordinator.commit)
        textField.isBordered = false
        textField.isBezeled = false
        textField.drawsBackground = false
        textField.focusRingType = .none
        textField.font = .preferredFont(forTextStyle: .body)
        textField.textColor = .textColor
        textField.stringValue = text
        textField.onCancel = onCancel
        return textField
    }

    func updateNSView(_ textField: NSTextField, context: Context) {
        if textField.stringValue != text {
            textField.stringValue = text
        }

        if let textField = textField as? SelectAllTextField {
            textField.onCancel = onCancel
            textField.selectAllOnNextFocus()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onCommit: onCommit)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        @Binding private var text: String
        private let onCommit: () -> Void

        init(text: Binding<String>, onCommit: @escaping () -> Void) {
            _text = text
            self.onCommit = onCommit
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let textField = notification.object as? NSTextField else { return }
            text = textField.stringValue
        }

        @objc func commit() {
            onCommit()
        }
    }
}

private final class SelectAllTextField: NSTextField {
    var onCancel: (() -> Void)?
    private var shouldSelectAllOnFocus = true

    func selectAllOnNextFocus() {
        guard shouldSelectAllOnFocus else { return }

        DispatchQueue.main.async { [weak self] in
            guard let self, self.shouldSelectAllOnFocus else { return }
            self.window?.makeFirstResponder(self)
            self.currentEditor()?.selectAll(nil)
            self.shouldSelectAllOnFocus = false
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onCancel?()
            return
        }

        super.keyDown(with: event)
    }
}

#Preview {
    SidebarView()
        .environmentObject(AppState())
        .frame(width: 250, height: 500)
}
