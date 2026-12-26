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

/// What the person picked in Settings.
@MainActor
@Observable
public final class AppSettings {
    static let placeKey = "place"
    static let checksGitHubKey = "checksGitHub"

    public var place: AppPlace {
        didSet { if place != oldValue { defaults.set(place.rawValue, forKey: Self.placeKey) } }
    }

    /// Whether Wyskr may go online to ask GitHub for new commits. Off until the person turns it on.
    public var checksGitHub: Bool {
        didSet { if checksGitHub != oldValue { defaults.set(checksGitHub, forKey: Self.checksGitHubKey) } }
    }

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        place = defaults.string(forKey: Self.placeKey).flatMap(AppPlace.init) ?? .menuBarAndDock
        checksGitHub = defaults.bool(forKey: Self.checksGitHubKey)
    }
}
