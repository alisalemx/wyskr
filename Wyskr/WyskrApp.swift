import AppKit
import SwiftUI
import WyskrCore

@main
struct WyskrApp: App {
    static let windowID = "main"

    @State private var store: ProjectStore
    @State private var servers: ServerMonitor
    @State private var git = GitMonitor()
    @State private var runner: ServerRunner
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    init() {
        let store = ProjectStore()
        _store = State(initialValue: store)
        let servers = ServerMonitor(store: store)
        _servers = State(initialValue: servers)
        let runner = ServerRunner(monitor: servers)
        _runner = State(initialValue: runner)
        delegate.runner = runner
    }

    var body: some Scene {
        Window("Wyskr", id: Self.windowID) {
            MainWindow()
                .environment(store)
                .environment(git)
                .environment(servers)
                .environment(runner)
        }
        .defaultSize(width: 720, height: 480)

        // The cat is a stand-in until Wyskr has its own menu bar icon.
        MenuBarExtra("Wyskr", systemImage: "cat") {
            MenuBarPanel()
                .environment(store)
                .environment(git)
                .environment(servers)
                .environment(runner)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Stops the servers Wyskr started before it quits, because their output has nowhere to go after that.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var runner: ServerRunner?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let runner, runner.isRunningAny else { return .terminateNow }
        Task {
            await runner.stopAll()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
