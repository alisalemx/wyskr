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
    let runner: ServerRunner
    let crashAlerts: CrashAlerts
    let rightClickMenu = RightClickMenu()

    init(defaults: UserDefaults = .standard, notifications: any Notifications) {
        settings = AppSettings(defaults: defaults)
        store = ProjectStore(defaults: defaults)
        git = GitMonitor(settings: settings)
        servers = ServerMonitor(store: store)
        runner = ServerRunner(monitor: servers, defaults: defaults)
        crashAlerts = CrashAlerts(runner: runner, settings: settings, notifications: notifications)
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
            .environment(model.runner)
            .environment(model.crashAlerts)
            .environment(model.rightClickMenu)
    }
}
