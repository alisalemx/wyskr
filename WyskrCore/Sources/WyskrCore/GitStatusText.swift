import Foundation

/// The words for a status, kept out of the views so tests can check them.
extension GitState {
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
        case .compared(_, 0, 0): return "Up to date"
        case .compared(_, let ahead, 0): return "\(ahead) to push"
        case .compared(_, 0, let behind): return "\(behind) to pull"
        case .compared(_, let ahead, let behind): return "\(ahead) to push, \(behind) to pull"
        }
    }

    /// The same with arrows, for where there's little room.
    public var shortRemoteText: String {
        guard hasCommits, case .compared(_, let ahead, let behind) = remote, ahead + behind > 0 else { return remoteText }
        return [ahead > 0 ? "↑\(ahead)" : nil, behind > 0 ? "↓\(behind)" : nil].compactMap(\.self).joined(separator: " ")
    }

    /// When the project was last fetched, for next to `remoteText`. Nothing when there's no comparison to date.
    public func fetchText(now: Date = .now, short: Bool = false) -> String? {
        guard hasCommits, case .compared = remote else { return nil }
        guard let lastFetch else { return "last fetch unknown" }
        let word = short ? "fetched" : "last fetched"
        return "\(word) \(Self.age(of: lastFetch, now: now, short: short) ?? "just now")"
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
