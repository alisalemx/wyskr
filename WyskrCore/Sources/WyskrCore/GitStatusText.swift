import Foundation

/// The words for a status, kept out of the views so tests can check them.
extension GitState {
    /// The branch, then everything the line under a project's name can say. It's for the tooltip, because both may be shortened.
    public func fullText(now: Date = .now) -> String {
        guard case .status(let status) = self else { return summary }
        return status.headText + "\n" + status.words(now: now).map(\.text).joined(separator: " · ")
    }

    /// The branch and its uncommitted changes, or why there's no status.
    public var summary: String {
        switch self {
        case .status(let status): "\(status.headText) · \(status.changesText)"
        case .notGit: "Not a Git project"
        case .folderMissing: "Folder not found"
        case .gitNotInstalled: "Git isn’t installed"
        case .unreadable: "Git couldn’t read this project"
        }
    }
}

extension GitStatus {
    public var headText: String {
        switch head {
        case .branch(let name): name
        case .detached(let commit): "No branch, at \(commit)"
        }
    }

    public var changesText: String {
        if conflicts > 0 { return "\(Self.count(changes, "change")), \(Self.count(conflicts, "conflict"))" }
        return changes == 0 ? "No changes" : Self.count(changes, "change")
    }

    /// How the branch compares with the remote. The two counts only mean something next to `lastFetch`.
    public var remoteText: String {
        guard hasCommits else { return "No commits yet" }
        switch remote {
        case .none: return "No remote branch"
        case .missing(let upstream): return "No copy of \(upstream) on this Mac"
        case .compared(_, 0, 0) where !hasNewCommits: return "Up to date"
        case .compared(_, let ahead, let behind):
            return [
                ahead > 0 ? "\(ahead) to push" : nil,
                behind > 0 ? "\(behind) to pull" : nil,
                hasNewCommits ? newCommitsText(behind: behind) : nil,
            ].compactMap(\.self).joined(separator: ", ").capitalizedFirst
        }
    }

    /// Whether GitHub has commits that nothing has fetched yet.
    var hasNewCommits: Bool { gitHubCheck?.hasNewCommits ?? false }

    /// Wyskr doesn't know how many there are, only that there are some.
    func newCommitsText(behind: Int) -> String {
        behind > 0 ? "more on GitHub" : "new commits to pull"
    }

    /// The same with arrows, for where there's little room.
    public var shortRemoteText: String {
        guard hasCommits, case .compared(_, let ahead, let behind) = remote else { return remoteText }
        if ahead + behind == 0 { return hasNewCommits ? (changes > 0 ? "↓" : "New commits") : remoteText }
        let new = hasNewCommits ? (behind > 0 ? "↓\(behind)+" : "↓") : behind > 0 ? "↓\(behind)" : nil
        return [ahead > 0 ? "↑\(ahead)" : nil, new].compactMap(\.self).joined(separator: " ")
    }

    /// The last time Wyskr knew what the remote had, from a fetch or from asking GitHub.
    var lastCompared: Date? {
        [lastFetch, gitHubCheck?.date].compactMap(\.self).max()
    }

    /// When the project was last fetched or checked on GitHub, for next to `remoteText`. Nothing when there's no comparison to date.
    public func fetchText(now: Date = .now, short: Bool = false) -> String? {
        guard hasCommits, case .compared = remote else { return nil }
        guard let (date, isCheck) = shownComparison else { return "last fetch unknown" }
        let word = (short ? "" : "last ") + (isCheck ? "checked" : "fetched")
        return "\(word) \(Self.age(of: date, now: now, short: short) ?? "just now")"
    }

    /// Only how long ago that was, for where there's no room for more.
    func fetchAge(now: Date) -> String? {
        guard hasCommits, case .compared = remote, let date = shownComparison?.date else { return nil }
        return Self.age(of: date, now: now, short: true) ?? "just now"
    }

    /// New commits come from the check, so its date goes with them even when another branch was fetched after it.
    private var shownComparison: (date: Date, isCheck: Bool)? {
        if let check = gitHubCheck, check.hasNewCommits || check.date == lastCompared { return (check.date, true) }
        return lastCompared.map { ($0, false) }
    }

    /// Like "3 hours ago" or "3h ago". Nothing in the first minute.
    static func age(of date: Date, now: Date, short: Bool) -> String? {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        let units = [(7 * 24 * 60, "week"), (24 * 60, "day"), (60, "hour"), (1, "minute")]
        guard let (size, unit) = units.first(where: { minutes >= $0.0 }) else { return nil }
        let number = minutes / size
        return "\(short ? "\(number)\(unit.prefix(1))" : count(number, unit)) ago"
    }

    static func count(_ number: Int, _ word: String) -> String {
        "\(number) \(word)\(number == 1 ? "" : "s")"
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
