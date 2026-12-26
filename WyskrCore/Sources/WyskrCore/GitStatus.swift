import Foundation

/// What Wyskr knows about a project's Git status.
public enum GitState: Hashable, Sendable {
    case status(GitStatus)
    case notGit
    case folderMissing
    case gitNotInstalled
    case unreadable
}

public struct GitStatus: Hashable, Sendable {
    public enum Head: Hashable, Sendable {
        case branch(String)
        /// A commit is checked out and no branch is.
        case detached(commit: String)
    }

    public enum Remote: Hashable, Sendable {
        /// The branch doesn't follow one on a remote.
        case none
        /// The branch follows one that this copy of the project doesn't have, because it was deleted or never fetched.
        case missing(upstream: String)
        case compared(upstream: String, ahead: Int, behind: Int)
    }

    /// What GitHub said when Wyskr last asked it for the branch's latest commit.
    public struct GitHubCheck: Hashable, Sendable {
        public let date: Date
        /// Whether GitHub has commits that this copy of the project doesn't. It can't say how many.
        public let hasNewCommits: Bool
    }

    public internal(set) var head = Head.branch("")
    public internal(set) var hasCommits = true
    public internal(set) var remote = Remote.none
    /// Files and untracked folders that `git status` lists. One with both staged and unstaged changes counts once.
    public internal(set) var changes = 0
    /// How many of the changes are merge conflicts.
    public internal(set) var conflicts = 0
    /// When anything was last fetched into the project, from any remote. Nothing when Git has no record, like right after a clone.
    public internal(set) var lastFetch: Date?
    /// Nothing when checking is off, or when GitHub's answer doesn't fit what the project has now.
    public internal(set) var gitHubCheck: GitHubCheck?
}

extension GitStatus {
    /// Reads what `git status --porcelain=v2 --branch -z` prints.
    init(porcelain: String) {
        // Split by byte, because Swift joins a separator with an accent that starts the name after it.
        var fields = porcelain.utf8.split(separator: 0).makeIterator()
        var commit = "", branch = "", upstream: String?, counts: [Int]?

        while let field = fields.next() {
            let parts = field.split(separator: UInt8(ascii: " "), maxSplits: 2).map { String(decoding: $0, as: UTF8.self) }
            switch parts.first {
            case "#" where parts.count == 3:
                switch parts[1] {
                case "branch.oid": commit = parts[2]
                case "branch.head": branch = parts[2]
                case "branch.upstream": upstream = parts[2]
                case "branch.ab": counts = parts[2].split(separator: " ").compactMap { Int($0).map(abs) }
                default: break
                }
            case "1", "?":
                changes += 1
            case "2":
                changes += 1
                // A renamed file's old name comes as a field of its own.
                _ = fields.next()
            case "u":
                changes += 1
                conflicts += 1
            default:
                break
            }
        }

        hasCommits = commit != "(initial)"
        head = branch == "(detached)" ? .detached(commit: String(commit.prefix(7))) : .branch(branch)
        if let upstream {
            remote = if let counts, counts.count == 2 {
                .compared(upstream: upstream, ahead: counts[0], behind: counts[1])
            } else {
                .missing(upstream: upstream)
            }
        }
    }
}

extension GitState {
    /// Reads a project's status without changing the project, using the network, or running a program the project names.
    static func read(_ project: Project, with git: Git? = .find(), gitHub answer: GitHubAnswer? = nil) async -> GitState {
        guard FileManager.default.fileExists(atPath: project.path) else { return .folderMissing }
        // A file in a worktree or a submodule, and a folder everywhere else.
        guard FileManager.default.fileExists(atPath: project.folder.appending(path: ".git").path) else { return .notGit }
        guard let git else { return .gitNotInstalled }
        do {
            var status = try await git.status(of: project.path)
            if let answer { status.gitHubCheck = await git.compare(answer, in: project.path, status) }
            return .status(status)
        } catch {
            return .unreadable
        }
    }
}

extension Git {
    func status(of folder: String) async throws -> GitStatus {
        let output = try await run(
            [
                "status", "--porcelain=v2", "--branch", "-z", "--ahead-behind",
                // Looking for changes inside a submodule starts another Git with the submodule's own settings, which `settings` can't reach.
                "--ignore-submodules=dirty",
            ],
            in: folder, settings: try await settingsWithoutHelpers(in: folder))
        var status = GitStatus(porcelain: output)
        if case .compared = status.remote { status.lastFetch = try await lastFetch(in: folder) }
        return status
    }

    /// Turns off the helper programs that `git status` would start, which are the file watcher and filters like Git LFS.
    /// The sandbox would block them too, but then Git gives up on the whole status.
    private func settingsWithoutHelpers(in folder: String) async throws -> [(name: String, value: String)] {
        let names = try await run(["config", "--list", "--name-only", "-z"], in: folder)
            .utf8.split(separator: 0).map { String(decoding: $0, as: UTF8.self) }
        let filters = Set(names.compactMap { name -> String? in
            guard name.hasPrefix("filter."), let end = name.lastIndex(of: "."), end > name.index(name.startIndex, offsetBy: 6)
            else { return nil }
            return String(name[..<end])
        })
        return [("core.fsmonitor", "false")] + filters.sorted().flatMap {
            [("\($0).clean", ""), ("\($0).process", ""), ("\($0).required", "false")]
        }
    }

    /// Git writes `FETCH_HEAD` on every fetch, and leaves it empty when the fetch fails. Each worktree has its own.
    private func lastFetch(in folder: String) async throws -> Date? {
        let output = try await run(["rev-parse", "--path-format=absolute", "--git-common-dir"], in: folder)
        let common = URL(filePath: String(output.dropLast()), directoryHint: .isDirectory)
        let worktrees = try? FileManager.default.contentsOfDirectory(
            at: common.appending(path: "worktrees"), includingPropertiesForKeys: nil)
        return ([common] + (worktrees ?? [])).compactMap { directory -> Date? in
            let values = try? directory.appending(path: "FETCH_HEAD")
                .resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            return values?.fileSize ?? 0 > 0 ? values?.contentModificationDate : nil
        }.max()
    }
}
