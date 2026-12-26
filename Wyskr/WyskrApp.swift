import AppKit
import SwiftUI
import WyskrCore

@main
struct WyskrApp: App {
    static let windowID = "main"

    @State private var settings: AppSettings
    @State private var store: ProjectStore
    @State private var servers: ServerMonitor
    @State private var git: GitMonitor
    @State private var runner: ServerRunner
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    init() {
        let settings = AppSettings()
        _settings = State(initialValue: settings)
        _git = State(initialValue: GitMonitor(settings: settings))
        let store = ProjectStore()
        _store = State(initialValue: store)
        let servers = ServerMonitor(store: store)
        _servers = State(initialValue: servers)
        let runner = ServerRunner(monitor: servers)
        _runner = State(initialValue: runner)
        delegate.runner = runner
        delegate.settings = settings
        delegate.store = store
    }

    var body: some Scene {
        Window("Wyskr", id: Self.windowID) {
            MainWindow()
                .environment(settings)
                .environment(store)
                .environment(git)
                .environment(servers)
                .environment(runner)
        }
        .defaultSize(width: 900, height: 620)
        .onChange(of: settings.place) { settings.place.apply() }
        .commands {
            CommandGroup(replacing: .appInfo) { AboutButton() }
        }

        // It opens only when asked, and isn't listed in the Window menu.
        Window("About Wyskr", id: AboutView.windowID) { AboutView() }
            .windowStyle(.hiddenTitleBar)
            .windowResizability(.contentSize)
            .windowBackgroundDragBehavior(.enabled)
            .defaultPosition(.center)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
            .commandsRemoved()

        Settings {
            SettingsView().environment(settings).environment(git).environment(store)
        }

        MenuBarExtra(isInserted: Binding { settings.place.isInMenuBar } set: { settings.place = settings.place.withMenuBarIcon($0) }) {
            MenuBarPanel()
                .environment(settings)
                .environment(store)
                .environment(git)
                .environment(servers)
                .environment(runner)
        } label: {
            MenuBarIcon()
                .environment(servers)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var runner: ServerRunner?
    var settings: AppSettings?
    var store: ProjectStore?

    func applicationWillFinishLaunching(_ notification: Notification) {
        settings?.place.apply()
    }

    /// Opening at login is quiet. The window stays closed until the person asks for it.
    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        guard event?.eventID == kAEOpenApplication,
              event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem else { return }
        for window in NSApp.windows where window.styleMask.contains(.titled) { window.close() }
    }

    /// Folders dropped on the Dock icon. It takes them all at once, so there's one message about them.
    func application(_ application: NSApplication, open urls: [URL]) {
        let folders = urls.filter(ProjectStore.canAdd)
        guard let store, !folders.isEmpty else { return }
        FolderChooser.add(folders, to: store)
    }

    /// Closing the window never quits Wyskr, because quitting stops the servers it started.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Stops the servers Wyskr started before it quits, because their output has nowhere to go after that.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let runner, runner.isRunningAny else { return .terminateNow }
        Task {
            await runner.stopAll()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
