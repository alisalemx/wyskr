import SwiftUI

@main
struct WyskrApp: App {
    static let windowID = "main"

    var body: some Scene {
        Window("Wyskr", id: Self.windowID) {
            MainWindow()
        }
        .defaultSize(width: 720, height: 480)

        // The cat is a stand-in until Wyskr has its own menu bar icon.
        MenuBarExtra("Wyskr", systemImage: "cat") {
            MenuBarPanel()
        }
        .menuBarExtraStyle(.window)
    }
}
