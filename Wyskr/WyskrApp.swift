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

        // The cat is a stand-in until Wyskr has its own menu bar icon.
        MenuBarExtra("Wyskr", systemImage: "cat") {
            MenuBarPanel()
                .environment(store)
        }
        .menuBarExtraStyle(.window)
    }
}
