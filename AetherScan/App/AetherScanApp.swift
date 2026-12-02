import SwiftUI

@main
struct AetherScanApp: App {
    @Environment(\.openWindow) private var openWindow
    @StateObject private var updateController = AppUpdateController()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(updateController)
        }
        .defaultSize(width: 960, height: 680)
        .windowResizability(.contentMinSize)
        .windowStyle(.automatic)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(L10n.text("about.menuItem")) {
                    openWindow(id: "about")
                }
                Divider()
                Button(L10n.text("update.menuItem")) {
                    updateController.checkForUpdates()
                    openWindow(id: "about")
                }
                .disabled(updateController.isBusy || updateController.hasReadyUpdate)
            }
            ScanCommands()
        }

        Window(L10n.text("about.title"), id: "about") {
            AboutView()
                .environmentObject(updateController)
        }
        .defaultSize(width: 500, height: 560)
        .windowResizability(.contentMinSize)
    }
}

private struct ScanCommands: Commands {
    @FocusedValue(\.refreshScan) private var refreshScan

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button(L10n.text("button.refresh")) { refreshScan?() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(refreshScan == nil)
        }
    }
}

extension FocusedValues {
    private struct RefreshScanKey: FocusedValueKey {
        typealias Value = () -> Void
    }

    var refreshScan: (() -> Void)? {
        get { self[RefreshScanKey.self] }
        set { self[RefreshScanKey.self] = newValue }
    }
}
