import Foundation
import Observation

/// What GitHub said when the person asked whether there's a newer version of Wyskr.
public enum UpdateAnswer: Equatable, Sendable {
    case newer(AppVersion)
    case upToDate
    case noAnswer
}

/// Whether there's a newer version of Wyskr. It only says so, and never downloads or installs one.
@MainActor
@Observable
public final class UpdateMonitor {
    static let latestKey = "latestVersion"
    static let lastAnswerKey = "lastUpdateCheck"

    /// How long Wyskr waits before it asks again, after an answer and after none.
    static let checkInterval: TimeInterval = 24 * 60 * 60
    static let retryInterval: TimeInterval = 60 * 60

    typealias Ask = @Sendable () async throws -> AppVersion

    /// The version that's open now.
    public let current: AppVersion?
    private var latest: AppVersion?
    private var lastAnswer: Date?
    private var isChecking = false
    /// Whether it's asking GitHub because the person chose to.
    public private(set) var isCheckingNow = false
    private var hasFailed = false

    /// Whether it's asking GitHub for any reason, so Settings can't start a second check.
    public var isAsking: Bool { isChecking || isCheckingNow }

    @ObservationIgnored private var lastFailure: Date?
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let ask: Ask

    public convenience init(settings: AppSettings, defaults: UserDefaults = .standard, version: String) {
        self.init(settings: settings, defaults: defaults, current: AppVersion(version)) { try await GitHub.latestVersion() }
    }

    init(settings: AppSettings, defaults: UserDefaults, current: AppVersion?, ask: @escaping Ask) {
        self.settings = settings
        self.defaults = defaults
        self.current = current
        self.ask = ask
        // Remembered, so opening Wyskr often doesn't ask more often.
        latest = defaults.string(forKey: Self.latestKey).flatMap(AppVersion.init)
        lastAnswer = defaults.object(forKey: Self.lastAnswerKey) as? Date
    }

    /// The newer version, when there is one. Turning the check off hides it right away.
    public var newVersion: AppVersion? {
        guard settings.checksForUpdates, let latest, let current, latest > current else { return nil }
        return latest
    }

    /// What the check found, for Settings. Nothing while it's off.
    public func status(now: Date = .now) -> (title: String, detail: String)? {
        guard settings.checksForUpdates, let current else { return nil }
        if isAsking { return ("Checking GitHub…", "You have \(current).") }
        func checked(short: Bool) -> String? {
            lastAnswer.map { "checked \(GitStatus.age(of: $0, now: now, short: short) ?? "just now")" }
        }
        if let newVersion {
            // Short enough to stay on one line beside its button.
            if hasFailed { return ("Wyskr \(newVersion) is out", "No answer to the last check.") }
            return ("Wyskr \(newVersion) is out", "You have \([current.description, checked(short: true)].compactMap(\.self).joined(separator: ", ")).")
        }
        if hasFailed { return ("No answer from GitHub", "Wyskr tries again in about an hour.") }
        guard let checked = checked(short: false) else { return nil }
        return ("You have the latest version", "\(current), \(checked).")
    }

    /// Checks when it's due, until the task is cancelled. It looks at the clock often, because a Mac sleeps through a long wait.
    public func watch() async {
        while !Task.isCancelled {
            await check()
            try? await Task.sleep(for: .seconds(10 * 60), tolerance: .seconds(60))
        }
    }

    /// Asks GitHub, when that's turned on and the last time was long enough ago.
    public func check(now: Date = .now) async {
        guard settings.checksForUpdates else { return forget() }
        guard !isChecking, !isCheckingNow else { return }
        // A clock that was set back doesn't stop it for longer.
        if let lastAnswer, abs(now.timeIntervalSince(lastAnswer)) < Self.checkInterval { return }
        if let lastFailure, abs(now.timeIntervalSince(lastFailure)) < Self.retryInterval { return }
        isChecking = true
        defer { isChecking = false }
        let answer = try? await ask()
        // It may have been turned off while it waited.
        guard settings.checksForUpdates else { return forget() }
        remember(answer, now: now)
    }

    /// Asks GitHub once because the person chose to, also when the check is turned off. Only keeps the answer when it's on.
    /// Nothing when it's already asking.
    public func checkNow(now: Date = .now) async -> UpdateAnswer? {
        guard !isCheckingNow else { return nil }
        isCheckingNow = true
        defer { isCheckingNow = false }
        let answer = try? await ask()
        if settings.checksForUpdates { remember(answer, now: now) }
        guard let answer, let current else { return .noAnswer }
        return answer > current ? .newer(answer) : .upToDate
    }

    private func remember(_ answer: AppVersion?, now: Date) {
        hasFailed = answer == nil
        lastFailure = answer == nil ? now : nil
        guard let answer else { return }
        latest = answer
        lastAnswer = now
        defaults.set("\(answer)", forKey: Self.latestKey)
        defaults.set(now, forKey: Self.lastAnswerKey)
    }

    /// Turned off means nothing is kept, and turning it on again asks right away.
    private func forget() {
        lastFailure = nil
        guard latest != nil || lastAnswer != nil || hasFailed else { return }
        latest = nil
        lastAnswer = nil
        hasFailed = false
        defaults.removeObject(forKey: Self.latestKey)
        defaults.removeObject(forKey: Self.lastAnswerKey)
    }
}
