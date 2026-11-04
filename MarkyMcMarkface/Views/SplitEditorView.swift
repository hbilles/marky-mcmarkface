import SwiftUI

struct SplitEditorView: View {
    @Binding var text: String
    let fontSize: CGFloat
    @Binding var synchronizeScrolling: Bool
    @StateObject private var scrollSynchronizer = ScrollSynchronizer()

    var body: some View {
        HSplitView {
            // Editor pane
            VStack(spacing: 0) {
                PaneHeader(icon: "square.and.pencil", title: "Editor")
                Divider()
                SimpleEditorView(text: $text, fontSize: fontSize, onScrollViewReady: {
                    scrollSynchronizer.attach($0, to: .editor)
                })
            }
            .frame(minWidth: 250)

            // Preview pane
            VStack(spacing: 0) {
                HStack {
                    PaneHeader(icon: "doc.richtext", title: "Preview")
                    Toggle(isOn: $synchronizeScrolling) {
                        Label("Sync scrolling", systemImage: "link")
                    }
                    .toggleStyle(.button)
                    .font(.caption)
                    .help("Keep the editor and preview at matching positions through the note")
                    .padding(.trailing, 12)
                }
                .background(Color(nsColor: .windowBackgroundColor))
                Divider()
                SimplePreviewView(content: text, fontSize: fontSize, onScrollViewReady: {
                    scrollSynchronizer.attach($0, to: .preview)
                })
            }
            .frame(minWidth: 250)
            .background(Color(nsColor: .textBackgroundColor))
        }
        .onAppear { scrollSynchronizer.isEnabled = synchronizeScrolling }
        .onChange(of: synchronizeScrolling) { _, value in scrollSynchronizer.isEnabled = value }
        .onDisappear { scrollSynchronizer.disconnect() }
    }
}

// MARK: - Pane Header

private struct PaneHeader: View {
    let icon: String
    let title: String

    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(.secondary)
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

#Preview {
    SplitEditorView(
        text: .constant("# Hello World\n\nThis is a **test**."),
        fontSize: 14,
        synchronizeScrolling: .constant(false)
    )
    .frame(width: 800, height: 600)
}
