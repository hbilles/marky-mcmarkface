import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        TabView {
            Form {
                Section("Font") {
                    HStack {
                        Text("Font Size: \(Int(appState.fontSize))")
                        Slider(value: $appState.fontSize, in: 10...32, step: 1)
                    }
                }

                Section("Editor") {
                    Picker("Default View Mode", selection: $appState.viewMode) {
                        Text("Editor Only").tag(ViewMode.editorOnly)
                        Text("Split View").tag(ViewMode.split)
                        Text("Preview Only").tag(ViewMode.previewOnly)
                    }
                }
            }
            .tabItem {
                Label("General", systemImage: "gear")
            }
            .padding()
        }
        .frame(width: 400, height: 200)
    }
}

#Preview {
    SettingsView()
        .environmentObject(AppState())
}
