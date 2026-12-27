import Foundation
import Observation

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
    private var hasFailed = false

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

    /// What Settings says under the switch.
    public func text(now: Date = .now) -> String {
        guard settings.checksForUpdates else { return Self.explanation }
        if isChecking { return "Checking GitHub…" }
        if hasFailed { return "Couldn’t get an answer from GitHub. Wyskr tries again in about an hour." }
        // Settings says what's newer in a row of its own.
        guard newVersion == nil, let current, let lastAnswer else { return Self.explanation }
        return "You have the latest version, \(current). Checked \(GitStatus.age(of: lastAnswer, now: now, short: false) ?? "just now")."
    }

    private static let explanation = "Asks GitHub about once a day. It doesn’t need an account, and never installs anything."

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
        guard !isChecking else { return }
        // A clock that was set back doesn't stop it for longer.
        if let lastAnswer, abs(now.timeIntervalSince(lastAnswer)) < Self.checkInterval { return }
        if let lastFailure, abs(now.timeIntervalSince(lastFailure)) < Self.retryInterval { return }
        isChecking = true
        defer { isChecking = false }
        let answer = try? await ask()
        // It may have been turned off while it waited.
        guard settings.checksForUpdates else { return forget() }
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
