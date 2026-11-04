import SwiftUI
import AppKit

enum NotebookTheme {
    static let accent = Color(red: 0.47, green: 0.38, blue: 0.76)
}

struct SidebarView: View {
    @EnvironmentObject var appState: AppState
    @State private var editingItemID: UUID?
    @State private var editingName = ""
    @State private var itemToDelete: DeletableItem?

    enum DeletableItem: Identifiable {
        case document(UUID), folder(UUID)
        var id: UUID {
            switch self { case .document(let id), .folder(let id): return id }
        }
    }

    private var isSearching: Bool { !appState.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            notebookHeader
            Button { appState.isQuickSwitcherPresented = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.and.text.magnifyingglass")
                    Text("Open a note…")
                    Spacer()
                    Text("⌘O").font(.system(size: 10, design: .monospaced))
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(8)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                NotesSearchField(text: $appState.searchText, focusRequest: appState.focusSearchRequest)
                if !appState.searchText.isEmpty {
                    Button { appState.searchText = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Clear search")
                        .accessibilityLabel("Clear search")
                }
            }
            .font(.system(size: 12))
            .padding(8)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.65), in: RoundedRectangle(cornerRadius: 7))
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            Picker("Notes to show", selection: $appState.notebookScope) {
                ForEach(NotebookScope.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
            Divider()

            if appState.notebookDocuments.isEmpty && (isSearching || appState.notebookScope != .all || appState.folders.isEmpty) {
                emptyState
            } else {
                noteList
            }
            Divider()
            HStack {
                Text("\(appState.documents.count) notes")
                    .foregroundStyle(.secondary)
                Spacer()
                if appState.notebookScope == .recent {
                    Text("Recently opened").foregroundStyle(.secondary)
                } else {
                    Menu {
                        ForEach(SortOrder.allCases) { order in
                            Button {
                                appState.sortOrder = order
                                appState.persistPreferences()
                            } label: {
                                if appState.sortOrder == order { Label(order.label, systemImage: "checkmark") }
                                else { Text(order.label) }
                            }
                        }
                    } label: { Label(appState.sortOrder == .title ? "Name (A–Z)" : appState.sortOrder.rawValue, systemImage: "arrow.up.arrow.down") }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Sort notes")
                }
            }
            .font(.system(size: 11))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .alert(deleteTitle, isPresented: Binding(
            get: { itemToDelete != nil }, set: { if !$0 { itemToDelete = nil } }
        )) {
            Button("Cancel", role: .cancel) { itemToDelete = nil }
            Button("Delete", role: .destructive) {
                switch itemToDelete {
                case .document(let id): appState.deleteDocument(id)
                case .folder(let id): appState.deleteFolder(id)
                case nil: break
                }
                itemToDelete = nil
            }
        } message: {
            if case .folder = itemToDelete {
                Text("The notebook will be removed. Its notes will be kept in Unfiled notes.")
            } else {
                Text("This note will be permanently deleted. This cannot be undone.")
            }
        }
    }

    private var notebookHeader: some View {
        HStack(spacing: 10) {
            Image(systemName: "book.closed.fill")
                .font(.system(size: 17))
                .foregroundStyle(NotebookTheme.accent)
                .frame(width: 30, height: 30)
                .background(NotebookTheme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text("YOUR NOTEBOOK").font(.system(size: 9, weight: .semibold)).tracking(1.3).foregroundStyle(.secondary)
                Text("Marky McMarkface").font(.system(size: 13, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            Menu {
                Button("New note") { appState.createNewDocument(in: appState.selectedFolderID) }
                Button("New notebook…") { appState.isShowingNewFolderDialog = true }
            } label: { Image(systemName: "plus").font(.system(size: 13, weight: .medium)) }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Create a note or notebook")
            .accessibilityLabel("Create a note or notebook")
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }

    private var noteList: some View {
        ScrollViewReader { proxy in
            List(selection: $appState.selectedDocumentID) {
                if isSearching || appState.notebookScope != .all {
                    Section(isSearching ? "Search results · \(appState.notebookDocuments.count)" : appState.notebookScope == .pinned ? "Pinned notes" : "Recently opened") {
                        ForEach(appState.notebookDocuments) { document in noteRow(document, showNotebook: true) }
                    }
                } else {
                    Section {
                        ForEach(appState.rootDocuments) { document in noteRow(document) }
                        if appState.rootDocuments.isEmpty {
                            Text("No unfiled notes").font(.caption).foregroundStyle(.secondary)
                        }
                    } header: {
                        HStack {
                            Text("Unfiled notes")
                            Spacer()
                            Button { appState.createNewDocument() } label: { Image(systemName: "plus") }
                                .buttonStyle(.borderless)
                                .help("New unfiled note")
                                .accessibilityLabel("New unfiled note")
                        }
                    }
                    if !appState.folders.isEmpty {
                        Section("Notebooks") {
                            ForEach(appState.sortedFolders) { folder in
                                HStack(spacing: 6) {
                                    if editingItemID == folder.id {
                                        Image(systemName: "folder").foregroundStyle(.secondary)
                                        renameLabel(id: folder.id, title: folder.name) { appState.renameFolder(folder.id, to: $0) }
                                    } else {
                                        Button {
                                            appState.setFolderExpanded(folder.id, expanded: appState.collapsedFolderIDs.contains(folder.id))
                                        } label: {
                                            HStack(spacing: 6) {
                                                Image(systemName: appState.collapsedFolderIDs.contains(folder.id) ? "chevron.right" : "chevron.down")
                                                    .font(.system(size: 9, weight: .semibold)).frame(width: 10)
                                                Image(systemName: "folder").foregroundStyle(.secondary)
                                                Text(folder.name).lineLimit(1)
                                                Spacer(minLength: 0)
                                            }.contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("\(appState.collapsedFolderIDs.contains(folder.id) ? "Expand" : "Collapse") \(folder.name)")
                                    }
                                    Text("\(appState.documentsInFolder(folder.id).count)").font(.caption).foregroundStyle(.secondary)
                                    Button { appState.createNewDocument(in: folder.id) } label: { Image(systemName: "plus") }
                                        .buttonStyle(.borderless).help("New note in \(folder.name)")
                                        .accessibilityLabel("New note in \(folder.name)")
                                }
                                .font(.system(size: 12, weight: .medium))
                                .padding(.vertical, 4)
                                .id(folder.id)
                                .contextMenu {
                                    Button("New note") { appState.createNewDocument(in: folder.id) }
                                    Button("Rename notebook") { startRename(folder.id, title: folder.name) }
                                    Divider()
                                    Button("Delete notebook", role: .destructive) { itemToDelete = .folder(folder.id) }
                                }
                                if !appState.collapsedFolderIDs.contains(folder.id) {
                                    ForEach(appState.documentsInFolder(folder.id)) { document in
                                        noteRow(document).padding(.leading, 16)
                                    }
                                    if appState.documentsInFolder(folder.id).isEmpty {
                                        Button("Add the first note") { appState.createNewDocument(in: folder.id) }
                                            .font(.caption).buttonStyle(.borderless).padding(.leading, 24)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .onAppear {
                let folderID = appState.selectedDocument?.folderID
                let target = folderID.flatMap { appState.collapsedFolderIDs.contains($0) ? $0 : nil }
                    ?? appState.selectedDocumentID
                if let id = target {
                    DispatchQueue.main.async { proxy.scrollTo(id) }
                }
            }
            .onChange(of: appState.folders.count) { old, new in
                if new > old, let id = appState.selectedFolderID {
                    DispatchQueue.main.async { proxy.scrollTo(id, anchor: .bottom) }
                }
            }
            .onChange(of: appState.selectedDocumentID) { _, id in
                if let id { DispatchQueue.main.async { proxy.scrollTo(id) } }
            }
            .onChange(of: appState.isQuickSwitcherPresented) { _, presented in
                if !presented, let id = appState.selectedDocumentID {
                    DispatchQueue.main.async { proxy.scrollTo(id) }
                }
            }
        }
    }

    private func noteRow(_ document: MarkdownDocument, showNotebook: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: appState.pinnedDocumentIDs.contains(document.id) ? "pin.fill" : "doc.text")
                .font(.system(size: 12))
                .foregroundStyle(appState.pinnedDocumentIDs.contains(document.id) ? NotebookTheme.accent : Color.secondary)
                .frame(width: 14)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                renameLabel(id: document.id, title: document.title) { appState.renameDocument(document.id, to: $0) }
                if showNotebook {
                    Text(appState.notebookName(for: document)).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                }
                if isSearching, let excerpt = document.excerpt(matching: appState.searchText) {
                    Text(excerpt).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 13))
        .padding(.vertical, 3)
        .tag(document.id)
        .contextMenu {
            Button(appState.pinnedDocumentIDs.contains(document.id) ? "Unpin note" : "Pin note") { appState.togglePin(document.id) }
            Divider()
            Button("Rename note") { startRename(document.id, title: document.title) }
            Menu("Move to notebook") {
                Button("Unfiled notes") { appState.moveDocument(document.id, to: nil) }
                Divider()
                ForEach(appState.sortedFolders) { folder in
                    Button(folder.name) { appState.moveDocument(document.id, to: folder.id) }
                }
            }
            Button("Reveal in Finder") { appState.revealDocumentInFinder(document) }
            Divider()
            Button("Delete note", role: .destructive) { itemToDelete = .document(document.id) }
        }
    }

    @ViewBuilder
    private func renameLabel(id: UUID, title: String, commit: @escaping (String) -> Void) -> some View {
        if editingItemID == id {
            RenameTextField(text: $editingName, onCommit: {
                let name = editingName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { commit(name) }
                editingItemID = nil
            }, onCancel: { editingItemID = nil })
            .frame(height: 20)
        } else {
            Text(title).lineLimit(1).help(title)
        }
    }

    private func startRename(_ id: UUID, title: String) { editingName = title; editingItemID = id }

    private var deleteTitle: String {
        switch itemToDelete {
        case .document(let id): return "Delete ‘\(appState.documents.first { $0.id == id }?.title ?? "note")’?"
        case .folder(let id): return "Delete ‘\(appState.folders.first { $0.id == id }?.name ?? "notebook")’?"
        case nil: return "Delete item?"
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: isSearching ? "magnifyingglass" : appState.notebookScope == .pinned ? "pin.slash" : "note.text")
                .font(.system(size: 25)).foregroundStyle(.tertiary)
            Text(isSearching ? "No matching notes" : appState.notebookScope == .pinned ? "No pinned notes" : "No notes here yet")
                .font(.system(size: 13, weight: .medium))
            Text(isSearching ? "Try a title, notebook, or phrase." : appState.notebookScope == .pinned ? "Pin a note to keep it close." : "Start with an idea worth keeping.")
                .font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button(isSearching ? "Clear search" : appState.notebookScope == .pinned ? "Show all notes" : "New note") {
                if isSearching { appState.searchText = "" }
                else if appState.notebookScope == .pinned { appState.notebookScope = .all }
                else { appState.createNewDocument(in: appState.selectedFolderID) }
            }.buttonStyle(.borderless)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - New Folder Dialog

struct NewFolderDialog: View {
    @Binding var folderName: String
    @Binding var isPresented: Bool
    let onCreate: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Text("New notebook")
                .font(.headline)

            TextField("Notebook name", text: $folderName)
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
                .disabled(folderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
    }
}

// MARK: - Rename Text Field

struct RenameTextField: NSViewRepresentable {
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

// Focus synchronously for keyboard commands so the next keystroke cannot reach the editor.
extension Notification.Name {
    static let focusNotebookSearch = Notification.Name("focusNotebookSearch")
}

struct NotesSearchField: NSViewRepresentable {
    @Binding var text: String
    let focusRequest: Int

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: text)
        field.placeholderString = "Search notes"
        field.setAccessibilityLabel("Search notes")
        field.font = .systemFont(ofSize: 12)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.delegate = context.coordinator
        context.coordinator.field = field
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        if context.coordinator.lastFocusRequest != focusRequest {
            context.coordinator.lastFocusRequest = focusRequest
            // The sidebar may have just been revealed by the command.
            DispatchQueue.main.async {
                if field.currentEditor() == nil { context.coordinator.focus() }
            }
        }
    }

    @MainActor final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NotesSearchField
        weak var field: NSTextField?
        var lastFocusRequest: Int
        private var observer: NSObjectProtocol?

        init(_ parent: NotesSearchField) {
            self.parent = parent
            lastFocusRequest = parent.focusRequest
            super.init()
            observer = NotificationCenter.default.addObserver(forName: .focusNotebookSearch, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.focus() }
            }
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }

        func focus() {
            guard let field, let window = field.window, window.attachedSheet == nil else { return }
            window.makeFirstResponder(field)
            field.currentEditor()?.selectAll(nil)
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field else { return }
            parent.text = field.stringValue
        }
    }
}
