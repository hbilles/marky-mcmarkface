import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .frame(minWidth: 200)
        } detail: {
            MainEditorView()
        }
        .frame(minWidth: 800, minHeight: 600)
        .onAppear {
            appState.loadDocuments()
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AppState())
}
