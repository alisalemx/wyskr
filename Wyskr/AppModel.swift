import SwiftUI
import WyskrCore

/// Everything the views read, and the view that goes in each of Wyskr's places. A view that can't find what it reads closes
/// the whole app, so every place gets all of it from here, and the tests open the same ones.
@MainActor
final class AppModel {
    let settings: AppSettings
    let store: ProjectStore
    let git: GitMonitor
    let servers: ServerMonitor
    let refresher: Refresher
    let runner: ServerRunner
    let crashAlerts: CrashAlerts
    let updates: UpdateMonitor
    let rightClickMenu = RightClickMenu()
    let shortcutListener: ShortcutListener

    init(defaults: UserDefaults = .standard, version: String = AboutView.version, notifications: any Notifications) {
        settings = AppSettings(defaults: defaults)
        shortcutListener = ShortcutListener(settings: settings)
        store = ProjectStore(defaults: defaults)
        git = GitMonitor(settings: settings)
        servers = ServerMonitor(store: store)
        refresher = Refresher(store: store, git: git, servers: servers)
        runner = ServerRunner(monitor: servers, defaults: defaults)
        crashAlerts = CrashAlerts(runner: runner, settings: settings, notifications: notifications)
        updates = UpdateMonitor(settings: settings, defaults: defaults, version: version)
    }

    var window: some View { MainWindow().reads(self) }
    var settingsWindow: some View { SettingsView().reads(self) }
    var panel: some View { MenuBarPanel().reads(self) }
    var menuBarIcon: some View { MenuBarIcon().reads(self) }
}

extension View {
    /// Gives the views inside everything they read.
    func reads(_ model: AppModel) -> some View {
        environment(model.settings)
            .environment(model.store)
            .environment(model.git)
            .environment(model.servers)
            .environment(model.refresher)
            .environment(model.runner)
            .environment(model.crashAlerts)
            .environment(model.updates)
            .environment(model.rightClickMenu)
            .environment(model.shortcutListener)
    }
}
