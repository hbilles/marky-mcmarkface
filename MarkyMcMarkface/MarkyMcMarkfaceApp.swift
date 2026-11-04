import SwiftUI

@main
struct MarkyMcMarkfaceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = makeAppState()

    private static func makeAppState() -> AppState {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        let testPath = environment["MARKY_TEST_LIBRARY"]
        let isTestProcess = environment["XCTestConfigurationFilePath"] != nil
            || Bundle.main.bundleIdentifier?.hasSuffix(".testing") == true
        if testPath != nil || isTestProcess {
            let directory = testPath.map { URL(fileURLWithPath: $0, isDirectory: true) }
                ?? FileManager.default.temporaryDirectory.appendingPathComponent("MarkyMcMarkface-Testing")
            return AppState(
                documentManager: DocumentManager(appDirectory: directory),
                defaults: UserDefaults(suiteName: "com.local.MarkyMcMarkface.testing.preferences")!
            )
        }
        #endif
        return AppState()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .onAppear { appDelegate.appState = appState }
        }
        .windowStyle(.automatic)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Document") {
                    appState.createNewDocument()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("New Folder") {
                    appState.createNewFolder()
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }

            CommandGroup(replacing: .saveItem) {
                Button("Save") {
                    appState.saveCurrentDocument()
                }
                .keyboardShortcut("s", modifiers: .command)
            }

            CommandMenu("View") {
                Button("Editor Only") {
                    appState.viewMode = .editorOnly
                    appState.persistPreferences()
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("Split View") {
                    appState.viewMode = .split
                    appState.persistPreferences()
                }
                .keyboardShortcut("2", modifiers: .command)

                Button("Preview Only") {
                    appState.viewMode = .previewOnly
                    appState.persistPreferences()
                }
                .keyboardShortcut("3", modifiers: .command)

                Divider()

                Button("Increase Font Size") {
                    appState.increaseFontSize()
                }
                .keyboardShortcut("+", modifiers: .command)

                Button("Decrease Font Size") {
                    appState.decreaseFontSize()
                }
                .keyboardShortcut("-", modifiers: .command)

                Button("Reset Font Size") {
                    appState.resetFontSize()
                }
                .keyboardShortcut("0", modifiers: .command)
            }
        }

        Settings {
            SettingsView()
                .environmentObject(appState)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var appState: AppState?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Complete the debounce before quitting. Keep drafts in memory if saving fails.
        guard appState?.savePendingDocuments() != false else { return .terminateCancel }
        return .terminateNow
    }
}
