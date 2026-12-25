import SwiftUI
import WyskrCore

@main
struct WyskrApp: App {
    static let windowID = "main"

    @State private var store = ProjectStore()

    var body: some Scene {
        Window("Wyskr", id: Self.windowID) {
            MainWindow()
                .environment(store)
        }
        .defaultSize(width: 720, height: 480)

        MenuBarExtra {
            MenuBarPanel()
                .environment(store)
        } label: {
            // Asleep until Wyskr can tell when a server is running.
            MenuBarIcon(isServerRunning: false)
        }
        .menuBarExtraStyle(.window)
    }
}
