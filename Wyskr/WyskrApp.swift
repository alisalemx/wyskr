import AppKit
import SwiftUI
import WyskrCore

@main
struct WyskrApp: App {
    static let windowID = "main"

    @State private var model: AppModel
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    init() {
        let model = AppModel(notifications: SystemNotifications())
        _model = State(initialValue: model)
        delegate.model = model
    }

    var body: some Scene {
        Window("Wyskr", id: Self.windowID) {
            model.window
        }
        .defaultSize(width: 900, height: 620)
        .onChange(of: model.settings.place) { model.settings.place.apply() }
        .onChange(of: model.crashAlerts.clicks) {
            openWindow(id: Self.windowID)
            NSApp.activate()
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                AboutButton()
                UpdateButton().reads(model)
                CheckForUpdatesButton().reads(model)
            }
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
            model.settingsWindow
        }

        MenuBarExtra(isInserted: Binding { model.settings.place.isInMenuBar } set: { model.settings.place = model.settings.place.withMenuBarIcon($0) }) {
            model.panel
        } label: {
            model.menuBarIcon
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel?

    func applicationWillFinishLaunching(_ notification: Notification) {
        model?.settings.place.apply()
    }

    /// Opening at login is quiet. The window stays closed until the person asks for it.
    func applicationDidFinishLaunching(_ notification: Notification) {
        model?.shortcutListener.start { [weak self] in self?.model?.rightClickMenu.togglePanel() }
        if let updates = model?.updates { Task { await updates.watch() } }
        let event = NSAppleEventManager.shared().currentAppleEvent
        guard event?.eventID == kAEOpenApplication,
              event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem else { return }
        for window in NSApp.windows where window.styleMask.contains(.titled) { window.close() }
    }

    /// Folders dropped on the Dock icon. It takes them all at once, so there's one message about them.
    func application(_ application: NSApplication, open urls: [URL]) {
        let folders = urls.filter(ProjectStore.canAdd)
        guard let store = model?.store, !folders.isEmpty else { return }
        FolderChooser.add(folders, to: store)
    }

    /// Closing the window never quits Wyskr, because the menu bar icon and the notifications about crashes need it open.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Stops the servers Wyskr started before it quits, or gets them ready to go on without it, as the person picked in Settings.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Their output is gone after this, so there's nothing left for a click to show.
        model?.crashAlerts.clearAll()
        guard let model, model.runner.isRunningAny else { return .terminateNow }
        Task {
            await model.runner.quit(stoppingServers: model.settings.stopsServersOnQuit)
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
