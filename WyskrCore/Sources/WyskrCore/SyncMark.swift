import Foundation

/// What a project's mark says about how it compares with its remote branch.
public enum SyncMark: Hashable, Sendable {
    /// Nothing to commit, push, or pull, as of a fetch or a check on GitHub in the last day.
    case synced
    case changes, ahead, behind, aheadAndBehind, noRemoteBranch
    /// It looks synced, but the last fetch is too old to say so.
    case oldFetch
    /// Git can't say how it compares.
    case unknown

    /// Whether there's something for the person to do.
    public var needsAttention: Bool {
        switch self {
        case .changes, .ahead, .behind, .aheadAndBehind, .noRemoteBranch: true
        case .synced, .oldFetch, .unknown: false
        }
    }

    public var text: String {
        switch self {
        case .synced: "Synced as of the last fetch or check"
        case .changes: "Uncommitted changes"
        case .ahead: "Commits to push"
        case .behind: "Commits to pull"
        case .aheadAndBehind: "Commits to push and pull"
        case .noRemoteBranch: "No remote branch"
        case .oldFetch: "Last fetch is over a day old"
        case .unknown: "Can’t tell if it’s synced"
        }
    }
}

extension GitState {
    /// None for a folder that doesn't use Git.
    public func marks(now: Date = .now) -> [SyncMark] {
        switch self {
        case .status(let status): status.marks(now: now)
        case .notGit: []
        case .folderMissing, .gitNotInstalled, .unreadable: [.unknown]
        }
    }
}

extension GitStatus {
    /// One mark, or two when there are changes to commit as well as something else to do.
    public func marks(now: Date = .now) -> [SyncMark] {
        let remote = remoteMark(now: now)
        guard changes > 0 else { return remote.map { [$0] } ?? [] }
        return [.changes] + (remote.map { $0.needsAttention ? [$0] : [] } ?? [])
    }

    private func remoteMark(now: Date) -> SyncMark? {
        guard hasCommits else { return nil }
        switch remote {
        case .none:
            // Without a branch checked out, there's nothing to compare.
            if case .detached = head { return .unknown }
            return .noRemoteBranch
        case .missing: return .unknown
        case .compared(_, 0, 0) where !hasNewCommits:
            guard let lastCompared else { return .unknown }
            return now.timeIntervalSince(lastCompared) < 24 * 60 * 60 ? .synced : .oldFetch
        case .compared(_, _, 0) where !hasNewCommits: return .ahead
        case .compared(_, 0, _): return .behind
        case .compared: return .aheadAndBehind
        }
    }

    /// How much of the status fits on its line.
    public enum Length: CaseIterable, Sendable {
        case full
        /// Arrows for what there is to push or pull.
        case short
        /// Arrows, and only the age of the last fetch or check.
        case shortest
    }

    /// The status in a few words, and which of them need attention.
    public func words(now: Date = .now, _ length: Length = .full) -> [(text: String, needsAttention: Bool)] {
        let marks = marks(now: now)
        if marks == [.synced], let lastCompared {
            return [("Synced as of \(Self.age(of: lastCompared, now: now, short: true) ?? "now")", false)]
        }
        let isEven = if case .compared(_, 0, 0) = remote { !hasNewCommits } else { false }
        let fetch = fetchText(now: now, short: true)
        return [
            changes > 0 || (isEven && hasCommits) ? (changesText, changes > 0) : nil,
            isEven && hasCommits ? nil : (length == .full ? remoteText : shortRemoteText, marks.contains { $0 != .changes && $0.needsAttention }),
            (length == .shortest ? fetchAge(now: now) ?? fetch : fetch).map { ($0, false) },
        ].compactMap(\.self)
    }

    /// What there is to do, or what Wyskr can say instead.
    public func headline(now: Date = .now) -> String {
        let marks = marks(now: now)
        if marks == [.synced] { return "Synced" }
        if marks == [.oldFetch] { return SyncMark.oldFetch.text }
        guard hasCommits, case .compared(_, let ahead, let behind) = remote else {
            return changes > 0 ? "\(changesText), \(remoteText.prefix(1).lowercased() + remoteText.dropFirst())" : remoteText
        }
        let parts = [
            changes > 0 ? changesText : nil,
            ahead > 0 ? "\(Self.count(ahead, "commit")) to push" : nil,
            behind > 0 ? (ahead > 0 ? "\(behind) to pull" : "\(Self.count(behind, "commit")) to pull") : nil,
            hasNewCommits ? newCommitsText(behind: behind) : nil,
        ].compactMap(\.self)
        return parts.isEmpty ? SyncMark.unknown.text : parts.joined(separator: ", ").capitalizedFirst
    }
}
