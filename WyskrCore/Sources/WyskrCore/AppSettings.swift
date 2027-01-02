import Foundation
import Observation

/// Where the person finds Wyskr. There's no "neither", because then nothing would open it.
public enum AppPlace: String, CaseIterable, Sendable {
    case menuBarAndDock, menuBar, dock

    public var isInMenuBar: Bool { self != .dock }
    public var isInDock: Bool { self != .menuBar }

    /// The place after the menu bar icon comes or goes by itself, like when someone drags it out of the menu bar.
    /// Without the icon, Wyskr is always in the Dock.
    public func withMenuBarIcon(_ isShown: Bool) -> AppPlace {
        guard isShown != isInMenuBar else { return self }
        return isShown ? .menuBarAndDock : .dock
    }
}

/// What the headings in the list of projects are about.
public enum ProjectGrouping: String, CaseIterable, Sendable {
    case activity, gitStatus, folder
}

/// A web browser, by its bundle ID, because its name and place can change.
public struct Browser: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// What the person picked in Settings.
@MainActor
@Observable
public final class AppSettings {
    static let placeKey = "place"
    static let groupingKey = "grouping"
    static let browserKey = "browser"
    static let checksGitHubKey = "checksGitHub"
    static let notifiesOfCrashesKey = "notifiesOfCrashes"
    static let stopsServersOnQuitKey = "stopsServersOnQuit"
    static let checksForUpdatesKey = "checksForUpdates"
    static let panelShortcutKey = "panelShortcut"

    public var place: AppPlace {
        didSet { if place != oldValue { defaults.set(place.rawValue, forKey: Self.placeKey) } }
    }

    /// How the panel and the window group the projects.
    public var grouping: ProjectGrouping {
        didSet { if grouping != oldValue { defaults.set(grouping.rawValue, forKey: Self.groupingKey) } }
    }

    /// The browser that servers' addresses open in, or nil for the Mac's default one, whichever that is at the time. The
    /// name is saved too, so Settings can still say it after the browser is gone.
    public var browser: Browser? {
        didSet { if browser != oldValue { defaults.set(browser.map { ["id": $0.id, "name": $0.name] }, forKey: Self.browserKey) } }
    }

    /// Whether Wyskr may go online to ask GitHub for new commits. Off until the person turns it on.
    public var checksGitHub: Bool {
        didSet { if checksGitHub != oldValue { defaults.set(checksGitHub, forKey: Self.checksGitHubKey) } }
    }

    /// Whether a notification says that a server crashed. On until the person turns it off, and macOS asks them first anyway.
    public var notifiesOfCrashes: Bool {
        didSet { if notifiesOfCrashes != oldValue { defaults.set(notifiesOfCrashes, forKey: Self.notifiesOfCrashesKey) } }
    }

    /// Whether quitting Wyskr stops the servers it started. Off until the person turns it on.
    public var stopsServersOnQuit: Bool {
        didSet { if stopsServersOnQuit != oldValue { defaults.set(stopsServersOnQuit, forKey: Self.stopsServersOnQuitKey) } }
    }

    /// Whether Wyskr may go online to ask GitHub for its own latest version. Off until the person turns it on.
    public var checksForUpdates: Bool {
        didSet { if checksForUpdates != oldValue { defaults.set(checksForUpdates, forKey: Self.checksForUpdatesKey) } }
    }

    /// The keys that open the panel from any app. There are none until the person picks them, because any choice could clash
    /// with another app's.
    public var panelShortcut: PanelShortcut? {
        didSet { if panelShortcut != oldValue { defaults.set(panelShortcut.map { [$0.key, $0.modifiers.rawValue] }, forKey: Self.panelShortcutKey) } }
    }

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        place = defaults.string(forKey: Self.placeKey).flatMap(AppPlace.init) ?? .menuBarAndDock
        grouping = defaults.string(forKey: Self.groupingKey).flatMap(ProjectGrouping.init) ?? .activity
        if let saved = defaults.dictionary(forKey: Self.browserKey) as? [String: String], let id = saved["id"], let name = saved["name"] {
            browser = Browser(id: id, name: name)
        }
        checksGitHub = defaults.bool(forKey: Self.checksGitHubKey)
        notifiesOfCrashes = defaults.object(forKey: Self.notifiesOfCrashesKey) as? Bool ?? true
        stopsServersOnQuit = defaults.bool(forKey: Self.stopsServersOnQuitKey)
        checksForUpdates = defaults.bool(forKey: Self.checksForUpdatesKey)
        if let saved = defaults.array(forKey: Self.panelShortcutKey) as? [Int], saved.count == 2 {
            panelShortcut = PanelShortcut(key: saved[0], modifiers: .init(rawValue: saved[1]))
        }
    }
}
