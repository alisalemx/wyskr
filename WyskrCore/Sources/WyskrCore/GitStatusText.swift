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
    var headText: String {
        switch head {
        case .branch(let name): name
        case .detached(let commit): "No branch, at \(commit)"
        }
    }

    var changesText: String {
        if conflicts > 0 { return "\(Self.count(changes, "change")), \(Self.count(conflicts, "conflict"))" }
        return changes == 0 ? "No changes" : Self.count(changes, "change")
    }

    /// How the branch compares with the remote. The two counts only mean something next to `lastFetch`.
    public var remoteText: String {
        guard hasCommits else { return "No commits yet" }
        switch remote {
        case .none: return "Not linked to a remote branch"
        case .missing(let upstream): return "No copy of \(upstream) on this Mac"
        case .compared(_, 0, 0): return "Up to date"
        case .compared(_, let ahead, 0): return "\(ahead) ahead"
        case .compared(_, 0, let behind): return "\(behind) behind"
        case .compared(_, let ahead, let behind): return "\(ahead) ahead, \(behind) behind"
        }
    }

    private static func count(_ number: Int, _ word: String) -> String {
        "\(number) \(word)\(number == 1 ? "" : "s")"
    }
}
