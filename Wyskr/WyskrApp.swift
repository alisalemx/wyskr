import SwiftUI
import WyskrCore

@main
struct WyskrApp: App {
    static let windowID = "main"

    @State private var store: ProjectStore
    @State private var servers: ServerMonitor
    @State private var git = GitMonitor()

    init() {
        let store = ProjectStore()
        _store = State(initialValue: store)
        _servers = State(initialValue: ServerMonitor(store: store))
    }

    var body: some Scene {
        Window("Wyskr", id: Self.windowID) {
            MainWindow()
                .environment(store)
                .environment(git)
                .environment(servers)
        }
        .defaultSize(width: 720, height: 480)

        // The cat is a stand-in until Wyskr has its own menu bar icon.
        MenuBarExtra("Wyskr", systemImage: "cat") {
            MenuBarPanel()
                .environment(store)
                .environment(git)
                .environment(servers)
        }
        .menuBarExtraStyle(.window)
    }
}
