import SwiftUI

struct SplitEditorView: View {
    @Binding var text: String
    let fontSize: CGFloat

    var body: some View {
        HSplitView {
            // Editor pane
            VStack(spacing: 0) {
                PaneHeader(icon: "square.and.pencil", title: "Editor")
                Divider()
                SimpleEditorView(text: $text, fontSize: fontSize)
            }
            .frame(minWidth: 250)

            // Preview pane
            VStack(spacing: 0) {
                PaneHeader(icon: "doc.richtext", title: "Preview")
                Divider()
                SimplePreviewView(content: text, fontSize: fontSize)
            }
            .frame(minWidth: 250)
            .background(Color(nsColor: .textBackgroundColor))
        }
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
        fontSize: 14
    )
    .frame(width: 800, height: 600)
}
