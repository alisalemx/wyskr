import AppKit
import ServiceManagement
import SwiftUI
import WyskrCore

/// The Settings window.
struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ProjectStore.self) private var store

    var body: some View {
        // The question about removing a folder is a sheet here, like in the window.
        Questions(place: .window) { form }
    }

    private var form: some View {
        @Bindable var settings = settings
        return Form {
            Picker("Show Wyskr in", selection: $settings.place) {
                ForEach(AppPlace.allCases, id: \.self) { Text($0.title) }
            }
            .pickerStyle(.radioGroup)
            OpenAtLogin()
            Section { PanelShortcutSetting() }
            Section {
                GroupProjects()
                AddressBrowser()
            }
            Section {
                StopServersOnQuit()
                NotifyOfCrashes()
            }
            Section {
                CheckGitHub()
                CheckForUpdates()
            }
            WatchedFolders()
        }
        .formStyle(.grouped)
        .scrollDisabled(!isLong)
        .fixedSize(horizontal: false, vertical: !isLong)
        .frame(width: 420, height: isLong ? 600 : nil)
    }

    /// Scrolls when there are many folders, so the window never gets taller than the screen.
    private var isLong: Bool { store.parentFolders.count > 3 }
}

/// How the panel and the window group the projects.
struct GroupProjects: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Picker("Group projects by", selection: $settings.grouping) {
            ForEach(ProjectGrouping.allCases, id: \.self) { Text($0.title) }
        }
    }
}

private extension ProjectGrouping {
    var title: String {
        switch self {
        case .activity: "What’s running"
        case .gitStatus: "Git status"
        case .folder: "Folder"
        }
    }
}

/// The folders whose new projects show up by themselves. It's the one place that can remove a folder with none in it,
/// because the list has no project to Control-click then.
struct WatchedFolders: View {
    @Environment(ProjectStore.self) private var store
    @Environment(\.ask) private var ask

    var body: some View {
        if !store.parentFolders.isEmpty {
            Section {
                // By path, so a folder comes right before the ones inside it.
                ForEach(store.parentFolders.sorted { $0.path < $1.path }) { parent in
                    LabeledContent {
                        Button("Remove…") { ask(.removeParentFolder(parent)) }
                            .accessibilityLabel("Remove \(parent.displayPath)…")
                    } label: {
                        Text(parent.displayPath).lineLimit(1).truncationMode(.middle).help(parent.path)
                    }
                }
            } header: {
                Text("Watched folders")
                Text("New Git projects in these show up by themselves.")
            }
        }
    }
}

/// The switch for stopping servers together with Wyskr. It starts off, so quitting Wyskr doesn't interrupt anyone's work.
struct StopServersOnQuit: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Toggle(isOn: $settings.stopsServersOnQuit) {
            Text("Stop servers when Wyskr quits")
            Text("When this is off, servers that Wyskr started keep running.")
        }
    }
}

/// The switch for the notification about a crashed server. macOS has the last word, so this says when it's turned off there.
struct NotifyOfCrashes: View {
    @Environment(AppSettings.self) private var settings
    @Environment(CrashAlerts.self) private var alerts

    var body: some View {
        @Bindable var settings = settings
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $settings.notifiesOfCrashes) {
                Text("Notify when a server crashes")
                Text("Only covers servers that Wyskr started.")
            }
            if settings.notifiesOfCrashes, alerts.areTurnedOff {
                SystemSettingsNote(text: "Notifications for Wyskr are turned off in System Settings.", button: "Open Notifications…") {
                    alerts.openSystemSettings()
                }
            }
        }
        .task { await alerts.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await alerts.refresh() }
        }
        .onChange(of: settings.notifiesOfCrashes) {
            if settings.notifiesOfCrashes { Task { await alerts.ask() } }
        }
    }
}

/// The switch for asking GitHub about new commits. It starts off, because Wyskr only goes online when asked to.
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

/// The switch for asking GitHub whether there's a newer Wyskr. It starts off for the same reason.
struct CheckForUpdates: View {
    @Environment(AppSettings.self) private var settings
    @Environment(UpdateMonitor.self) private var updates

    var body: some View {
        @Bindable var settings = settings
        Toggle(isOn: $settings.checksForUpdates) {
            Text("Check for new versions of Wyskr")
            Text("Asks GitHub about once a day. It doesn’t need an account, and never installs anything.")
        }
        .onChange(of: settings.checksForUpdates) { Task { await updates.check() } }
        if updates.status() != nil {
            // Redraws every minute, so "checked 5 minutes ago" stays true.
            TimelineView(.everyMinute) { _ in
                if let status = updates.status() {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(status.title)
                            Text(status.detail).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        UpdateButton()
                        // Last, so it stays under the pointer when a check finds a newer version.
                        refreshButton
                    }
                }
            }
        }
    }

    /// The answer shows in the row, so there's no alert like the one from the menus.
    private var refreshButton: some View {
        Button {
            Task { await updates.checkNow() }
        } label: {
            Label {
                Text("Check for updates")
            } icon: {
                RefreshArrow(isWorking: updates.isAsking)
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .disabled(updates.isAsking)
        .help("Check for updates")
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
        SystemSettingsNote(
            text: isTurnedOff ? "Opening at login is turned off in System Settings." : "Opening at login didn’t change. Change it in System Settings.",
            button: "Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
    }
}

/// Says that macOS decides about the switch above it, with a button to the place where that can change.
private struct SystemSettingsNote: View {
    let text: String
    let button: String
    let open: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Button(button, action: open)
        }
    }
}

/// About, updates, Settings, and Quit, always in the window. Without the Dock icon, Wyskr has no menu of its own to find them in.
struct AppMenu: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Menu("Wyskr", systemImage: "gearshape") {
            AboutButton()
            UpdateButton()
            CheckForUpdatesButton()
            Button("Settings…") { openSettings() }
            Button("Quit") { NSApp.terminate(nil) }
        }
        .help("About, updates, Settings, and Quit")
    }
}

extension AppPlace {
    /// Shows or hides the Dock icon. macOS puts an app's windows behind the others when its icon leaves the Dock, so this
    /// brings back the ones that were open, like the Settings window the person is using.
    @MainActor func apply() {
        let policy: NSApplication.ActivationPolicy = isInDock ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        let wasActive = NSApp.isActive
        let open = NSApp.orderedWindows.filter { $0.isVisible && $0.styleMask.contains(.titled) }
        NSApp.setActivationPolicy(policy)
        guard wasActive else { return }
        Task {
            if !isInDock {
                // Wyskr stops being the app in front a moment after its icon goes, and its windows go behind then. Bringing
                // them back any sooner gets undone.
                for _ in 0..<50 where NSApp.isActive { try? await Task.sleep(for: .milliseconds(20)) }
            }
            // Twice at most, because macOS can turn down the first try while it's still changing over.
            for _ in 0..<2 {
                NSApp.activate()
                for window in open.reversed() { window.orderFrontRegardless() }
                open.first?.makeKey()
                try? await Task.sleep(for: .milliseconds(250))
                if NSApp.isActive { break }
            }
        }
    }
}
