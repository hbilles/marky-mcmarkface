import SwiftUI
import CryptoKit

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
                defaults: UserDefaults(suiteName: testingPreferencesSuite(for: testPath))!
            )
        }
        #endif
        return AppState()
    }

    static func testingPreferencesSuite(for libraryOverride: String?) -> String {
        let base = "com.local.MarkyMcMarkface.testing.preferences"
        guard let libraryOverride else { return base }
        let path = URL(fileURLWithPath: libraryOverride).standardizedFileURL.path
        let digest = SHA256.hash(data: Data(path.utf8)).prefix(8)
            .map { String(format: "%02x", $0) }.joined()
        return "\(base).\(digest)"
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
                Button("New Note") {
                    appState.createNewDocument(in: appState.selectedFolderID)
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("New Notebook…") {
                    appState.isShowingNewFolderDialog = true
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }

            CommandMenu("Navigate") {
                Button("Back") { appState.navigateHistory(direction: -1) }
                    .keyboardShortcut("[", modifiers: .command)
                    .disabled(!appState.canNavigateBack)
                Button("Forward") { appState.navigateHistory(direction: 1) }
                    .keyboardShortcut("]", modifiers: .command)
                    .disabled(!appState.canNavigateForward)
                Divider()
                Button("Open a Note…") { appState.isQuickSwitcherPresented = true }
                    .keyboardShortcut("o", modifiers: .command)
                Button("Search Notes") { appState.focusNotebookSearch() }
                    .keyboardShortcut("f", modifiers: .command)
                Button("Toggle Pin") {
                    if let id = appState.selectedDocumentID { appState.togglePin(id) }
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(appState.selectedDocumentID == nil)
            }

            CommandGroup(replacing: .saveItem) {
                Button("Save") {
                    appState.saveCurrentDocument()
                }
                .keyboardShortcut("s", modifiers: .command)
            }

            CommandGroup(after: .sidebar) {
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
