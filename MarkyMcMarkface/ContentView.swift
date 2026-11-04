import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var newNotebookName = ""

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 240, ideal: 270, max: 340)
        } detail: {
            MainEditorView()
        }
        .frame(minWidth: 800, minHeight: 600)
        .tint(NotebookTheme.accent)
        .accentColor(NotebookTheme.accent)
        .onChange(of: appState.focusSearchRequest) { _, _ in columnVisibility = .all }
        .sheet(isPresented: $appState.isQuickSwitcherPresented) {
            QuickSwitcherView().environmentObject(appState)
                .tint(NotebookTheme.accent)
        }
        .sheet(isPresented: $appState.isShowingNewFolderDialog) {
            NewFolderDialog(folderName: $newNotebookName, isPresented: $appState.isShowingNewFolderDialog) {
                let name = newNotebookName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { appState.createNewFolder(name: name) }
                newNotebookName = ""
            }
        }
        .alert("Error", isPresented: .init(
            get: { appState.errorMessage != nil },
            set: { if !$0 { appState.errorMessage = nil } }
        )) {
            Button("OK") {
                appState.errorMessage = nil
            }
        } message: {
            if let message = appState.errorMessage {
                Text(message)
            }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AppState())
}
