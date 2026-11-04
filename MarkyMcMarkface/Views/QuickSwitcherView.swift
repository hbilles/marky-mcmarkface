import SwiftUI
import AppKit

struct QuickSwitcherView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selectedID: UUID?

    private var results: [MarkdownDocument] { appState.quickSwitchResults(for: query) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").foregroundStyle(NotebookTheme.accent)
                SwitcherSearchField(text: $query, onMove: moveSelection, onOpen: openSelected, onCancel: { dismiss() })
                    .frame(height: 26)
                Text("esc").font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
            }
            .padding(18)
            Divider()
            HStack {
                Text(query.isEmpty ? "RECENTLY OPENED FIRST" : "MATCHING NOTES")
                    .font(.system(size: 9, weight: .semibold)).tracking(1)
                Spacer()
                Text("\(results.count)").font(.caption.monospacedDigit())
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 20).padding(.top, 12)
            if results.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "doc.text.magnifyingglass").font(.largeTitle).foregroundStyle(.tertiary)
                    Text("No matching notes").font(.headline)
                    Text("Search a title, notebook, or phrase from a note.").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, minHeight: 240)
            } else {
                ScrollViewReader { proxy in
                    List(selection: $selectedID) {
                        ForEach(results) { document in
                            HStack(spacing: 10) {
                                Image(systemName: appState.pinnedDocumentIDs.contains(document.id) ? "pin.fill" : "doc.text")
                                    .foregroundStyle(NotebookTheme.accent).frame(width: 20)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(document.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                    Text(appState.notebookName(for: document)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                                    if let excerpt = document.excerpt(matching: query) {
                                        Text(excerpt).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                                Spacer()
                            }
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                            .tag(document.id)
                            .id(document.id)
                            .onTapGesture(count: 2) { open(document.id) }
                        }
                    }
                    .listStyle(.inset)
                    .scrollContentBackground(.hidden)
                    .onChange(of: selectedID) { _, id in if let id { proxy.scrollTo(id) } }
                }
                .frame(height: 300)
            }
            Divider()
            HStack {
                Text("↑ ↓ to choose · Return to open").font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Open note", action: openSelected)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(selectedID == nil)
            }
            .padding(14)
        }
        .frame(width: 540)
        .onAppear { selectedID = results.first?.id }
        .onChange(of: query) { _, _ in selectedID = results.first?.id }
        .onChange(of: appState.documents.map(\.id)) { _, _ in
            if !results.contains(where: { $0.id == selectedID }) { selectedID = results.first?.id }
        }
    }

    private func moveSelection(_ delta: Int) {
        guard !results.isEmpty else { selectedID = nil; return }
        let index = results.firstIndex { $0.id == selectedID } ?? 0
        selectedID = results[min(results.count - 1, max(0, index + delta))].id
    }

    private func openSelected() { if let selectedID { open(selectedID) } }
    private func open(_ id: UUID) { appState.openDocument(id); dismiss() }
}

private struct SwitcherSearchField: NSViewRepresentable {
    @Binding var text: String
    let onMove: (Int) -> Void
    let onOpen: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = SwitcherTextField()
        field.delegate = context.coordinator
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 17)
        field.placeholderString = "Open a note…"
        field.setAccessibilityLabel("Find a note")
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SwitcherSearchField
        init(_ parent: SwitcherSearchField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField { parent.text = field.stringValue }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            switch NSStringFromSelector(command) {
            case "moveDown:": parent.onMove(1)
            case "moveUp:": parent.onMove(-1)
            case "insertNewline:": parent.onOpen()
            case "cancelOperation:": parent.onCancel()
            default: return false
            }
            return true
        }
    }
}

private final class SwitcherTextField: NSTextField {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        window.initialFirstResponder = self
        window.makeFirstResponder(self)
    }
}
