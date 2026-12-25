import SwiftUI

@main
struct WhiskerApp: App {
    static let windowID = "main"

    var body: some Scene {
        Window("Whisker", id: Self.windowID) {
            MainWindow()
        }
        .defaultSize(width: 720, height: 480)

        // The cat is a stand-in until Whisker has its own menu bar icon.
        MenuBarExtra("Whisker", systemImage: "cat") {
            MenuBarPanel()
        }
        .menuBarExtraStyle(.window)
    }
}
