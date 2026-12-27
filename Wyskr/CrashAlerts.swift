import AppKit
import Observation
import UserNotifications
import WyskrCore

/// Says that a server crashed, with a notification that opens its project. It never has any of the server's output, or a
/// command the person typed, because macOS keeps notifications in a file and those can contain passwords or keys.
@MainActor
@Observable
final class CrashAlerts {
    /// A server whose notification was clicked. Every click is a new one, so a second click on the same server counts too.
    struct Clicked: Equatable {
        let id = UUID()
        let run: ServerRun

        static func == (one: Self, other: Self) -> Bool { one.id == other.id }
    }

    /// Whether the person turned off notifications for Wyskr in System Settings, or said no when macOS asked.
    private(set) var areTurnedOff = false
    /// Goes up with every click, because the window has to open even when there's no server left to show.
    private(set) var clicks = 0
    private(set) var clicked: Clicked?

    /// The notifications about servers that are still closed.
    @ObservationIgnored private var shown: [String: ServerRun] = [:]
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let notifications: any Notifications

    init(runner: ServerRunner, settings: AppSettings, notifications: any Notifications) {
        self.settings = settings
        self.notifications = notifications
        runner.onEvent = { [weak self] in self?.heard($0, about: $1) }
        notifications.onClick { [weak self] in self?.click($0) }
    }

    private func heard(_ event: ServerRunner.Event, about run: ServerRun) {
        switch event {
        case .started:
            forget(run.command.id)
            // The first start is when it's clear what the notifications are for. macOS only asks the person once.
            if settings.notifiesOfCrashes { Task { await ask() } }
        case .crashed:
            guard settings.notifiesOfCrashes else { return }
            let id = UUID().uuidString
            shown[id] = run
            Task { await notifications.show(id, title: run.crashTitle, text: run.crashText) }
        case .cleared:
            forget(run.command.id)
        }
    }

    /// Takes the notification away once it's out of date.
    private func forget(_ command: StartCommand.ID) {
        let old = shown.filter { $0.value.command.id == command }.map(\.key)
        guard !old.isEmpty else { return }
        for id in old { shown[id] = nil }
        notifications.remove(old)
    }

    func clearAll() {
        notifications.remove(Array(shown.keys))
        shown = [:]
    }

    /// Lets macOS ask the person, unless it already did.
    func ask() async {
        await notifications.ask()
        await refresh()
    }

    func refresh() async {
        let areTurnedOff = await notifications.areTurnedOff()
        if areTurnedOff != self.areTurnedOff { self.areTurnedOff = areTurnedOff }
    }

    private func click(_ id: String) {
        clicked = shown.removeValue(forKey: id).map { Clicked(run: $0) }
        clicks += 1
    }

    /// The server to show, once.
    func takeClicked() -> Clicked? {
        defer { if clicked != nil { clicked = nil } }
        return clicked
    }

    func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") else { return }
        NSWorkspace.shared.open(url)
    }
}

extension ServerRun {
    var crashTitle: String {
        // A long name is cut off at the end, so the fact comes before the project's.
        "\(command.isTyped ? "Server" : command.name) crashed in \(project.name)"
    }

    var crashText: String {
        guard case .ended(let code) = state else { return "" }
        return "It closed with error \(code). Click to see its last output."
    }
}

/// What Wyskr needs from macOS's notifications. The tests have their own, because the real ones need the whole app.
@MainActor
protocol Notifications {
    /// Lets macOS ask the person for permission. It only does that once, and a no stays a no.
    func ask() async
    func areTurnedOff() async -> Bool
    func show(_ id: String, title: String, text: String) async
    func remove(_ ids: [String])
    func onClick(_ action: @escaping @MainActor (String) -> Void)
}

@MainActor
final class SystemNotifications: NSObject, Notifications, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private var action: (@MainActor (String) -> Void)?

    override init() {
        super.init()
        center.delegate = self
    }

    func ask() async {
        // An error means there's no permission, which `areTurnedOff` tells. No sound, because Wyskr is a quiet app.
        _ = try? await center.requestAuthorization(options: .alert)
    }

    func areTurnedOff() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    func show(_ id: String, title: String, text: String) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = text
        // Without permission nothing shows, and the project still says that the server closed.
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    func remove(_ ids: [String]) {
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func onClick(_ action: @escaping @MainActor (String) -> Void) {
        self.action = action
    }

    /// Shows it while Wyskr is in front too, because another project may be open.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let id = response.notification.request.identifier
        await action?(id)
    }
}
