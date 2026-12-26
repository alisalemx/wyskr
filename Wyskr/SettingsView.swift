import AppKit
import ServiceManagement
import SwiftUI
import WyskrCore

/// The Settings window.
struct SettingsView: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Form {
            Picker("Show Wyskr in", selection: $settings.place) {
                ForEach(AppPlace.allCases, id: \.self) { Text($0.title) }
            }
            .pickerStyle(.radioGroup)
            OpenAtLogin()
            Section { CheckGitHub() }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 420)
    }
}

/// The switch for asking GitHub about new commits. It starts off, because Wyskr never goes online otherwise.
struct CheckGitHub: View {
    @Environment(AppSettings.self) private var settings
    @Environment(GitMonitor.self) private var git

    var body: some View {
        @Bindable var settings = settings
        Toggle(isOn: $settings.checksGitHub) {
            Text("Check GitHub for new commits")
            Text(note)
        }
    }

    private var note: String {
        switch git.gitHubProblem {
        case .notInstalled where settings.checksGitHub:
            "This needs the GitHub CLI. Install it, then run “gh auth login” in a terminal."
        case .notSignedIn where settings.checksGitHub:
            "The GitHub CLI isn’t signed in. Run “gh auth login” in a terminal."
        default:
            "Checks every few minutes while the panel or window is open, using your GitHub CLI sign-in. It never fetches."
        }
    }
}

private extension AppPlace {
    var title: String {
        switch self {
        case .menuBarAndDock: "Menu bar and Dock"
        case .menuBar: "Menu bar"
        case .dock: "Dock"
        }
    }
}

/// The switch for opening Wyskr at login. macOS keeps this one, and the person can also change it in System Settings.
private struct OpenAtLogin: View {
    @State private var status = SMAppService.mainApp.status
    @State private var hasFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Open at login", isOn: Binding { status == .enabled } set: { set($0) })
            if status == .requiresApproval || hasFailed {
                LoginItemsNote(isTurnedOff: status == .requiresApproval)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = SMAppService.mainApp.status
            if status == .enabled { hasFailed = false }
        }
    }

    private func set(_ isOn: Bool) {
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            hasFailed = false
        } catch {
            hasFailed = true
        }
        status = SMAppService.mainApp.status
    }
}

/// Why the switch didn't change, and where to change it instead.
struct LoginItemsNote: View {
    let isTurnedOff: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(isTurnedOff ? "Opening at login is turned off in System Settings." : "Opening at login didn’t change. Change it in System Settings.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
        }
    }
}

/// About, Settings, and Quit for the window when Wyskr isn't in the Dock, because it has no menus in the menu bar then.
struct AppMenu: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Menu("Wyskr", systemImage: "gearshape") {
            AboutButton()
            Button("Settings…") { openSettings() }
            Button("Quit") { NSApp.terminate(nil) }
        }
        .help("About, Settings, and Quit")
    }
}

extension AppPlace {
    /// Shows or hides the Dock icon. macOS puts an app's windows away when its icon leaves the Dock, so this brings
    /// back the ones that were open, like the Settings window the person is using.
    @MainActor func apply() {
        let policy: NSApplication.ActivationPolicy = isInDock ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        let wasActive = NSApp.isActive
        let open = NSApp.orderedWindows.filter { $0.isVisible && $0.styleMask.contains(.titled) }
        NSApp.setActivationPolicy(policy)
        guard wasActive else { return }
        // On the next turn, because macOS puts them away after this one.
        DispatchQueue.main.async {
            NSApp.activate()
            for window in open.reversed() { window.orderFrontRegardless() }
            open.first?.makeKey()
        }
    }
}
