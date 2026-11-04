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
                            .onChange(of: appState.fontSize) { _, _ in
                                appState.persistPreferences()
                            }
                    }
                }

                Section("Editor") {
                    Toggle("Synchronize split-view scrolling", isOn: $appState.synchronizeScrolling)
                        .onChange(of: appState.synchronizeScrolling) { _, _ in
                            appState.persistPreferences()
                        }
                    Picker("Default View Mode", selection: $appState.viewMode) {
                        Text("Editor Only").tag(ViewMode.editorOnly)
                        Text("Split View").tag(ViewMode.split)
                        Text("Preview Only").tag(ViewMode.previewOnly)
                    }
                    .onChange(of: appState.viewMode) { _, _ in
                        appState.persistPreferences()
                    }
                }
            }
            .tabItem {
                Label("General", systemImage: "gear")
            }
            .padding()
        }
        .frame(width: 400, height: 240)
    }
}

#Preview {
    SettingsView()
        .environmentObject(AppState())
}
