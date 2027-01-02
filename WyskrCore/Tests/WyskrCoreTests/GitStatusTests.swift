import Foundation
import Testing
@testable import WyskrCore

/// Real repos in a throwaway folder, checked against what Git itself says.
final class GitStatusTests {
    private let root: URL
    private let git: Git

    init() throws {
        git = try #require(Git.find())
        let folder = FileManager.default.temporaryDirectory.appending(path: "wyskr-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        root = URL(filePath: try #require(try folder.resourceValues(forKeys: [.canonicalPathKey]).canonicalPath))
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: Helpers

    /// Runs Git the ordinary way, with nothing blocked.
    @discardableResult
    private func plainGit(_ arguments: String..., in folder: URL, mayFail: Bool = false) throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: git.program)
        process.arguments = ["-C", folder.path] + arguments
        process.environment = [
            "HOME": root.path, "PATH": "/usr/bin:/bin", "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_AUTHOR_NAME": "Test", "GIT_AUTHOR_EMAIL": "test@example.com",
            "GIT_COMMITTER_NAME": "Test", "GIT_COMMITTER_EMAIL": "test@example.com",
            // Otherwise a commit starts a clean-up that changes files in the background while a test compares them.
            "GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "maintenance.auto", "GIT_CONFIG_VALUE_0": "false",
        ]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        if !mayFail { try #require(process.terminationStatus == 0, "git \(arguments.joined(separator: " "))") }
        return String(decoding: data, as: UTF8.self)
    }

    private func write(_ text: String, to file: String, in folder: URL) throws {
        try Data(text.utf8).write(to: folder.appending(path: file))
    }

    private func commit(_ file: String, in folder: URL) throws {
        try write(file, to: file, in: folder)
        try plainGit("add", ".", in: folder)
        try plainGit("commit", "-qm", file, in: folder)
    }

    private func makeRepo(_ name: String, commits: [String] = ["one"]) throws -> URL {
        let folder = root.appending(path: name, directoryHint: .isDirectory)
        try plainGit("init", "-q", "-b", "main", name, in: root)
        for file in commits { try commit(file, in: folder) }
        return folder
    }

    private func clone(_ source: URL, as name: String) throws -> URL {
        try plainGit("clone", "-q", source.path, name, in: root)
        return root.appending(path: name, directoryHint: .isDirectory)
    }

    private func state(_ folder: URL) async -> GitState {
        await GitState.read(Project(path: folder.path), with: git)
    }

    private func status(_ folder: URL) async throws -> GitStatus {
        guard case .status(let status) = await state(folder) else {
            throw Git.Failure.failed
        }
        return status
    }

    private func expectSameChanges(_ status: GitStatus, in folder: URL) throws {
        let lines = try plainGit("status", "--porcelain", in: folder).split(separator: "\n")
        #expect(status.changes == lines.count)
    }

    /// Everything macOS records about each file and folder except when it was last read.
    private func snapshot(_ folder: URL) throws -> [String: String] {
        var result: [String: String] = [:]
        let paths = try FileManager.default.subpathsOfDirectory(atPath: folder.path)
        for path in [""] + paths {
            let full = folder.path + "/" + path
            var info = stat()
            try #require(lstat(full, &info) == 0)
            let contents = info.st_mode & S_IFMT == S_IFREG ? try Data(contentsOf: URL(filePath: full)).base64EncodedString() : ""
            result[path] = "\(info.st_ino) \(info.st_mode) \(info.st_size) \(info.st_mtimespec) \(info.st_ctimespec) \(contents)"
        }
        return result
    }

    /// Settings of its own, so the tests never read or change the real ones.
    @MainActor private func throwawaySettings() throws -> AppSettings {
        AppSettings(defaults: try #require(UserDefaults(suiteName: root.appending(path: "settings").path)))
    }

    @MainActor private func offlineMonitor() throws -> GitMonitor {
        GitMonitor(settings: try throwawaySettings()) { _ in
            Issue.record("It went online without being asked to")
            return [:]
        }
    }

    /// A copy that says it came from GitHub, with the real source still there to fetch from by its path.
    private func cloneFromGitHub(_ source: URL, as name: String) throws -> URL {
        let copy = try clone(source, as: name)
        try plainGit("remote", "set-url", "origin", "git@github.com:someone/\(name).git", in: copy)
        return copy
    }

    private func head(of folder: URL) throws -> String {
        String(try plainGit("rev-parse", "HEAD", in: folder).dropLast())
    }

    // MARK: Matching Git

    @Test func readsANewRepoWithNoCommits() async throws {
        let repo = try makeRepo("new", commits: [])
        try write("a", to: "a", in: repo)
        let status = try await status(repo)

        #expect(status.head == .branch("main"))
        #expect(!status.hasCommits)
        #expect(status.remote == .none)
        try expectSameChanges(status, in: repo)
    }

    @Test func countsEveryKindOfChangeWithNoRemote() async throws {
        let repo = try makeRepo("changes", commits: ["edited", "deleted", "moved-with-a-long-name", "both"])
        try write("new", to: "edited", in: repo)
        try FileManager.default.removeItem(at: repo.appending(path: "deleted"))
        try plainGit("mv", "moved-with-a-long-name", "? 1 é name\nwith a line break", in: repo)
        try write("staged", to: "both", in: repo)
        try plainGit("add", "both", in: repo)
        try write("again", to: "both", in: repo)
        try FileManager.default.createDirectory(at: repo.appending(path: "folder"), withIntermediateDirectories: true)
        try write("x", to: "folder/x", in: repo)
        try write("y", to: "folder/y", in: repo)
        try write("z", to: "\u{301}starts with an accent", in: repo)
        let status = try await status(repo)

        #expect(status.changes == 6)
        #expect(status.conflicts == 0)
        #expect(status.remote == .none)
        try expectSameChanges(status, in: repo)
    }

    @Test func leavesOutIgnoredFiles() async throws {
        let repo = try makeRepo("ignored")
        try write("secret\n", to: ".gitignore", in: repo)
        try plainGit("add", ".", in: repo)
        try plainGit("commit", "-qm", "ignore", in: repo)
        try write("x", to: "secret", in: repo)
        #expect(try await status(repo).changes == 0)
    }

    @Test func comparesWithTheLastFetch() async throws {
        let origin = try makeRepo("origin")
        let copy = try clone(origin, as: "copy")
        #expect(try await status(copy).remote == .compared(upstream: "origin/main", ahead: 0, behind: 0))
        #expect(try await status(copy).lastFetch == nil)

        try commit("mine", in: copy)
        try commit("theirs", in: origin)
        try commit("theirs too", in: origin)
        // Nothing has fetched yet, so the new commits can't show.
        #expect(try await status(copy).remote == .compared(upstream: "origin/main", ahead: 1, behind: 0))

        try plainGit("fetch", "-q", in: copy)
        let fetched = try await status(copy)
        #expect(fetched.remote == .compared(upstream: "origin/main", ahead: 1, behind: 2))
        #expect(try plainGit("rev-list", "--left-right", "--count", "HEAD...@{u}", in: copy) == "1\t2\n")
        #expect(abs(try #require(fetched.lastFetch).timeIntervalSinceNow) < 60)
    }

    @Test func doesNotCountAFetchThatFailed() async throws {
        let origin = try makeRepo("origin")
        let copy = try clone(origin, as: "copy")
        try FileManager.default.moveItem(at: origin, to: root.appending(path: "gone"))
        try plainGit("fetch", "-q", in: copy, mayFail: true)

        #expect(try await status(copy).lastFetch == nil)
    }

    @Test func saysWhenTheRemoteBranchIsGone() async throws {
        let copy = try clone(try makeRepo("origin"), as: "copy")
        try plainGit("update-ref", "-d", "refs/remotes/origin/main", in: copy)
        #expect(try await status(copy).remote == .missing(upstream: "origin/main"))
    }

    @Test func readsADetachedCommitAndAWorktree() async throws {
        let copy = try clone(try makeRepo("origin"), as: "copy")
        try plainGit("fetch", "-q", in: copy)
        let tree = root.appending(path: "tree", directoryHint: .isDirectory)
        try plainGit("worktree", "add", "-q", "--track", "-b", "feature", tree.path, "origin/main", in: copy)
        try plainGit("checkout", "-q", "--detach", in: copy)

        let short = try plainGit("rev-parse", "HEAD", in: copy).prefix(7)
        #expect(try await status(copy).head == .detached(commit: String(short)))
        let inTree = try await status(tree)
        #expect(inTree.head == .branch("feature"))
        #expect(inTree.lastFetch != nil)
    }

    @Test func countsConflicts() async throws {
        let repo = try makeRepo("conflict", commits: ["file"])
        try plainGit("checkout", "-qb", "other", in: repo)
        try write("theirs", to: "file", in: repo)
        try plainGit("commit", "-qam", "theirs", in: repo)
        try plainGit("checkout", "-q", "main", in: repo)
        try write("mine", to: "file", in: repo)
        try plainGit("commit", "-qam", "mine", in: repo)
        try plainGit("merge", "other", in: repo, mayFail: true)

        let status = try await status(repo)
        #expect(status.conflicts == 1)
        try expectSameChanges(status, in: repo)
    }

    @Test func explainsWhyThereIsNoStatus() async throws {
        let repo = try makeRepo("outer")
        let inside = repo.appending(path: "inside", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: inside, withIntermediateDirectories: true)
        #expect(await state(inside) == .notGit)
        #expect(await state(root.appending(path: "missing")) == .folderMissing)
        #expect(await GitState.read(Project(path: repo.path), with: nil) == .gitNotInstalled)

        // A broken `.git` doesn't fall back to the repo around it.
        try FileManager.default.createDirectory(at: inside.appending(path: ".git"), withIntermediateDirectories: true)
        #expect(await state(inside) == .unreadable)
    }

    // MARK: Changing nothing

    @Test func changesNoFileInTheProject() async throws {
        let copy = try clone(try makeRepo("origin", commits: ["one", "two"]), as: "copy")
        try plainGit("fetch", "-q", in: copy)
        try plainGit("update-index", "--split-index", in: copy)
        // Same contents with a new date, which makes a plain `git status` rewrite the index.
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1)], ofItemAtPath: copy.appending(path: "one").path)
        try write("changed", to: "two", in: copy)
        try write("new", to: "three", in: copy)

        let before = try snapshot(copy)
        #expect(before.keys.contains { $0.hasPrefix(".git/sharedindex") })
        #expect(try await status(copy).changes == 2)
        #expect(try snapshot(copy) == before)

        // Shows that this test would notice.
        try plainGit("status", in: copy)
        #expect(try snapshot(copy) != before)
    }

    @Test func cannotWriteEvenWhenAsked() async throws {
        let repo = try makeRepo("repo")
        let before = try snapshot(repo)
        await #expect(throws: Git.Failure.self) { try await git.run(["branch", "new"], in: repo.path) }
        await #expect(throws: Git.Failure.self) {
            try await git.run(["-c", "alias.x=!echo ran", "x"], in: repo.path)
        }
        #expect(try snapshot(repo) == before)
    }

    @Test func neverRunsAProgramTheProjectNames() async throws {
        let marker = root.appending(path: "ran").path
        func addHelpers(to folder: URL, filter: String) throws {
            try plainGit("config", "core.fsmonitor", "touch '\(marker)'; false", in: folder)
            try plainGit("config", "filter.\(filter).clean", "touch '\(marker)'; cat", in: folder)
            try plainGit("config", "filter.\(filter).required", "true", in: folder)
        }
        let library = try makeRepo("library")
        try write("* filter=a=b\n", to: ".gitattributes", in: library)
        try plainGit("add", ".", in: library)
        try plainGit("commit", "-qm", "attributes", in: library)

        let repo = try makeRepo("repo", commits: ["file"])
        try write("file filter=a=b\n", to: ".gitattributes", in: repo)
        try plainGit("-c", "protocol.file.allow=always", "submodule", "--quiet", "add", library.path, "library", in: repo)
        try plainGit("add", ".", in: repo)
        try plainGit("commit", "-qm", "library", in: repo)
        try addHelpers(to: repo, filter: "a=b")
        try plainGit("config", "filter.long.process", "touch '\(marker)'; false", in: repo)
        try write("changed", to: "file", in: repo)
        let submodule = repo.appending(path: "library", directoryHint: .isDirectory)
        try addHelpers(to: submodule, filter: "a=b")
        try write("changed", to: "one", in: submodule)

        try? FileManager.default.removeItem(atPath: marker)
        let before = try snapshot(repo)
        #expect(try await status(repo).changes == 1)
        #expect(!FileManager.default.fileExists(atPath: marker))
        #expect(try snapshot(repo) == before)

        // Shows that Git would have run them.
        try plainGit("--no-optional-locks", "status", in: repo)
        #expect(FileManager.default.fileExists(atPath: marker))
    }

    @Test func neverFetchesMissingFiles() async throws {
        let origin = try makeRepo("origin", commits: ["one", "two"])
        try plainGit("config", "uploadpack.allowFilter", "true", in: origin)
        try plainGit("clone", "-q", "--no-checkout", "--filter=blob:none", "file://\(origin.path)", "partial", in: root)
        let partial = root.appending(path: "partial", directoryHint: .isDirectory)
        try plainGit("reset", "-q", in: partial)
        try plainGit("rm", "-q", "--cached", "one", in: partial)
        try write("one!", to: "moved", in: partial)
        try plainGit("add", "moved", in: partial)

        // Git has to compare the file it doesn't have to see whether it was renamed.
        let before = try snapshot(partial)
        _ = await state(partial)
        #expect(try snapshot(partial) == before)
    }

    @Test func givesUpWhenGitTakesTooLong() async throws {
        let repo = try makeRepo("slow")
        // Reading a named pipe waits until something writes to it, and nothing does.
        let pipe = repo.appending(path: "pipe").path
        try #require(mkfifo(pipe, 0o600) == 0)
        await #expect(throws: Git.Failure.tookTooLong) {
            try await git.run(["config", "--file", pipe, "--list"], in: repo.path, timeout: 0.5)
        }
    }

    // MARK: The list

    @Test @MainActor func readsEveryProject() async throws {
        let projects = try (1...6).map { Project(path: try makeRepo("repo\($0)").path) }
        let monitor = try offlineMonitor()
        #expect(monitor.state(of: projects[0]) == nil)
        await monitor.refresh(projects)

        #expect(projects.allSatisfy { monitor.state(of: $0)?.summary == "main · No changes" })
        try write("new", to: "new", in: projects[3].folder)
        await monitor.refresh(projects)
        #expect(monitor.state(of: projects[3])?.summary == "main · 1 change")
    }

    @Test @MainActor func aNewProjectDoesNotWaitForTheOthers() async throws {
        let projects = try (1...6).map { Project(path: try makeRepo("repo\($0)").path) }
        let added = Project(path: try makeRepo("added").path)
        let monitor = try offlineMonitor()
        let first = Task { await monitor.refresh(projects) }
        // Lets the first reading start.
        await Task.yield()
        await monitor.refresh(projects + [added])

        #expect(monitor.state(of: added)?.summary == "main · No changes")
        await first.value
        #expect(projects.allSatisfy { monitor.state(of: $0) != nil })
    }

    // MARK: Checking GitHub

    @Test @MainActor func neverGoesOnlineUnlessTurnedOn() async throws {
        let project = Project(path: try cloneFromGitHub(try makeRepo("origin"), as: "copy").path)
        let monitor = try offlineMonitor()
        await monitor.refresh([project])
        await monitor.checkGitHub([project])
    }

    @Test @MainActor func saysWhatGitHubHasAndStopsWhenTurnedOff() async throws {
        let origin = try makeRepo("origin")
        let copy = try cloneFromGitHub(origin, as: "copy")
        let project = Project(path: copy.path)
        let settings = try throwawaySettings()
        settings.checksGitHub = true
        let gitHub = FakeGitHub(try head(of: origin))
        let monitor = GitMonitor(settings: settings) { try await gitHub.answer($0) }
        func status() -> GitStatus? {
            if case .status(let status)? = monitor.state(of: project) { status } else { nil }
        }
        let start = Date.now
        func check(minutes: Double) async {
            await monitor.refresh([project])
            await monitor.checkGitHub([project], now: start.addingTimeInterval(minutes * 60))
        }

        // The clone has no fetch on record, so only the check can say it's synced.
        await check(minutes: 0)
        #expect(await gitHub.asked == [[GitHubBranch(address: "https://github.com/someone/copy", ref: "refs/heads/main")!]])
        #expect(status()?.gitHubCheck == .init(date: start, hasNewCommits: false))
        #expect(status()?.marks() == [.synced])

        // New commits show after the next check, which waits its turn, and no file in the project changes.
        try commit("theirs", in: origin)
        await gitHub.set(try head(of: origin))
        let before = try snapshot(copy)
        await check(minutes: 4.9)
        #expect(await gitHub.asked.count == 1)
        await check(minutes: 5)
        #expect(await gitHub.asked.count == 2)
        #expect(status()?.gitHubCheck?.hasNewCommits == true)
        #expect(status()?.marks() == [.behind])
        #expect(try snapshot(copy) == before)

        // Offline keeps the last answer and its date, and waits as long as usual.
        await gitHub.set(nil)
        await check(minutes: 10)
        await check(minutes: 11)
        #expect(await gitHub.asked.count == 3)
        #expect(status()?.gitHubCheck == .init(date: start.addingTimeInterval(300), hasNewCommits: true))
        #expect(monitor.gitHubProblem == nil)

        // Fetching brings the commits in, so they get a count. Switching branches drops the answer.
        try plainGit("fetch", "-q", origin.path, "main:refs/remotes/origin/main", in: copy)
        await monitor.refresh([project])
        #expect(status()?.remote == .compared(upstream: "origin/main", ahead: 0, behind: 1))
        #expect(status()?.hasNewCommits == false)
        try plainGit("checkout", "-q", "-b", "other", "--track", "origin/main", in: copy)
        await monitor.refresh([project])
        #expect(status()?.gitHubCheck == nil)
        try plainGit("checkout", "-q", "main", in: copy)
        await monitor.refresh([project])
        #expect(status()?.gitHubCheck != nil)

        settings.checksGitHub = false
        await check(minutes: 60)
        #expect(await gitHub.asked.count == 3)
        #expect(status()?.gitHubCheck == nil)
    }

    @Test @MainActor func aRefreshReadsEverythingRightAwayAndChangesNothing() async throws {
        let repo = try makeRepo("repo")
        let defaults = try #require(UserDefaults(suiteName: root.appending(path: "list").path))
        let store = ProjectStore(defaults: defaults), monitor = try offlineMonitor()
        store.add([repo])
        let project = try #require(store.projects.first)
        let refresher = Refresher(store: store, git: monitor, servers: ServerMonitor(store: store))
        await refresher.refresh()
        #expect(monitor.state(of: project)?.summary == "main · No changes")
        #expect(refresher.phase == .done, "It says that it's done, and with the setting off it stays offline")

        try write("new", to: "new", in: repo)
        let before = try snapshot(repo)
        let first = Task { await refresher.refresh() }
        while refresher.phase != .working { await Task.yield() }
        let clock = ContinuousClock.now
        await refresher.refresh()
        #expect(ContinuousClock.now - clock < .milliseconds(200), "A second one does nothing")
        #expect(refresher.phase == .working)
        await first.value
        #expect(monitor.state(of: project)?.summary == "main · 1 change")
        #expect(try snapshot(repo) == before)
        for _ in 0..<50 where refresher.phase != .idle { try await Task.sleep(for: .milliseconds(100)) }
        #expect(refresher.phase == .idle)
    }

    @Test func noticesWhichProjectChanged() async throws {
        let origin = try makeRepo("origin"), copy = try clone(origin, as: "copy"), other = try makeRepo("other")
        let tree = root.appending(path: "tree", directoryHint: .isDirectory)
        try plainGit("worktree", "add", "-q", "--track", "-b", "feature", tree.path, "origin/main", in: copy)
        let projects = [copy, other, tree].map { Project(path: $0.path) }
        #expect(ProjectWatcher.repoFolder(of: projects[2]) == copy.appending(path: ".git").path)
        let watcher = await ProjectWatcher.watching(projects)
        /// Everything that changed up to now. macOS takes a moment to pass on a change.
        func changed() async throws -> Set<Project> {
            try await Task.sleep(for: .seconds(1))
            return watcher.takeChanged()
        }
        _ = try await changed()
        #expect(try await changed().isEmpty)

        try write("new", to: "new", in: other)
        #expect(try await changed() == [projects[1]])
        try FileManager.default.createDirectory(at: copy.appending(path: "a/b"), withIntermediateDirectories: true)
        try write("new", to: "a/b/c", in: copy)
        #expect(try await changed() == [projects[0]])
        // The worktree's branches and fetches are in the other copy's folder.
        try commit("two", in: origin)
        try plainGit("fetch", "-q", in: copy)
        #expect(try await changed() == [projects[0], projects[2]])
        // Reading doesn't count as a change, or Wyskr would keep itself busy.
        _ = try await status(copy)
        _ = try await status(tree)
        #expect(try await changed().isEmpty)
        try FileManager.default.moveItem(at: other, to: root.appending(path: "moved"))
        #expect(try await changed() == [projects[1]])
        #expect(try await changed().isEmpty)
        try FileManager.default.moveItem(at: root.appending(path: "moved"), to: other)
        #expect(try await changed() == [projects[1]])
    }

    /// In a process of its own, because the limit counts for all of it, and because a mistake here ends it.
    @Test func watchesManyProjectsAtOnce() async {
        await #expect(processExitsWith: .success) {
            // What macOS gives an app. `swift test` may have more.
            var files = rlimit()
            try #require(getrlimit(RLIMIT_NOFILE, &files) == 0)
            files.rlim_cur = 256
            try #require(setrlimit(RLIMIT_NOFILE, &files) == 0)
            func openFiles() -> Int { (0..<Int32(256)).count { fcntl($0, F_GETFD) != -1 } }

            let root = FileManager.default.temporaryDirectory.appending(path: "wyskr-tests-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: root) }
            let projects = (0..<200).map { Project(path: root.appending(path: "some/folder/project\($0)").path) }
            for project in projects {
                try FileManager.default.createDirectory(at: project.folder.appending(path: ".git"), withIntermediateDirectories: true)
            }
            let before = openFiles()
            // Twice, like the window and the panel.
            let watchers = [await ProjectWatcher.watching(projects), await ProjectWatcher.watching(projects)]
            // Git and the servers need some too.
            #expect(openFiles() - before < 20)
            try await Task.sleep(for: .seconds(1))
            for watcher in watchers { _ = watcher.takeChanged() }
            try Data().write(to: projects[150].folder.appending(path: "new"))
            try await Task.sleep(for: .seconds(1))
            for watcher in watchers { #expect(watcher.takeChanged() == [projects[150]]) }
        }
    }

    @Test @MainActor func watchingShowsEveryChange() async throws {
        let project = Project(path: try makeRepo("repo").path), still = Project(path: try makeRepo("still").path)
        let plain = root.appending(path: "plain", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
        let later = Project(path: plain.path)
        let monitor = try offlineMonitor()
        let watching = Task { await monitor.watch([project, still, later]) }
        defer { watching.cancel() }
        // Turns are further apart while the Mac is busy, like when other tests run.
        func shows(_ text: String, _ project: Project) async throws {
            for _ in 0..<800 where monitor.state(of: project)?.summary != text { try await Task.sleep(for: .milliseconds(50)) }
            #expect(monitor.state(of: project)?.summary == text)
        }
        try await shows("main · No changes", project)
        #expect(monitor.state(of: later) == .notGit)
        try write("new", to: "new", in: project.folder)
        try plainGit("init", "-q", "-b", "main", in: plain)
        try await shows("main · 1 change", project)
        // Each project shows as soon as it's read, so this one can come a moment later, or in the next turn.
        for _ in 0..<800 where monitor.state(of: later) == .notGit { try await Task.sleep(for: .milliseconds(50)) }
        #expect(monitor.state(of: later) != .notGit)
        try FileManager.default.removeItem(at: project.folder)
        try await shows(GitState.folderMissing.summary, project)
        #expect(monitor.state(of: still)?.summary == "main · No changes")
    }

    @Test @MainActor func aRefreshReadsAgainAfterAReadingThatHadStarted() async throws {
        let project = Project(path: try makeRepo("stuck").path)
        // The first reading waits for a pipe that nothing writes to until the test does.
        let config = project.folder.appending(path: ".git/config")
        let settings = try Data(contentsOf: config)
        try FileManager.default.removeItem(at: config)
        #expect(mkfifo(config.path, 0o600) == 0)
        let monitor = try offlineMonitor()
        let reading = Task { await monitor.refresh([project]) }
        while monitor.work == nil { try await Task.sleep(for: .milliseconds(20)) }
        let asked = Task { await monitor.refreshNow([project]) }
        try await Task.sleep(for: .milliseconds(100))

        try FileManager.default.moveItem(at: config, to: config.appendingPathExtension("pipe"))
        try settings.write(to: config)
        close(open(config.path + ".pipe", O_WRONLY | O_NONBLOCK))
        await reading.value
        try write("new", to: "new", in: project.folder)
        #expect(await asked.value)
        #expect(monitor.state(of: project)?.summary == "main · 1 change")
    }

    @Test @MainActor func aRefreshAsksGitHubWithoutWaitingItsTurn() async throws {
        let origin = try makeRepo("origin")
        let project = Project(path: try cloneFromGitHub(origin, as: "copy").path)
        let settings = try throwawaySettings()
        settings.checksGitHub = true
        let gitHub = FakeGitHub(try head(of: origin))
        let monitor = GitMonitor(settings: settings) { try await gitHub.answer($0) }
        await monitor.refresh([project])
        await monitor.checkGitHub([project])
        #expect(await gitHub.asked.count == 1)

        try commit("theirs", in: origin)
        await gitHub.set(try head(of: origin))
        #expect(await monitor.refreshNow([project]))
        #expect(await gitHub.asked.count == 2)
        #expect(monitor.state(of: project)?.marks() == [.behind])

        // Offline says so, and keeps the last answer.
        await gitHub.set(nil)
        #expect(await !monitor.refreshNow([project]))
        #expect(monitor.state(of: project)?.marks() == [.behind])

        settings.checksGitHub = false
        #expect(await monitor.refreshNow([project]))
        #expect(await gitHub.asked.count == 3)
    }

    @Test(arguments: [true, false]) @MainActor func showsWhichProjectsAreBeingChecked(isOnline: Bool) async throws {
        let onGitHub = Project(path: try cloneFromGitHub(try makeRepo("origin"), as: "copy").path)
        let local = Project(path: try makeRepo("local").path)
        let settings = try throwawaySettings()
        settings.checksGitHub = true
        let (asked, didAsk) = AsyncStream.makeStream(of: Void.self)
        let (answers, answer) = AsyncStream.makeStream(of: Void.self)
        let monitor = GitMonitor(settings: settings) { _ in
            didAsk.yield()
            for await _ in answers { break }
            if !isOnline { throw GitHub.Failure.unavailable }
            return [:]
        }
        await monitor.refresh([onGitHub, local])
        #expect(monitor.work == nil)

        let check = Task { await monitor.checkGitHub([onGitHub, local]) }
        for await _ in asked { break }
        #expect(monitor.work == .checkingGitHub)
        #expect(monitor.work(on: onGitHub) == .checkingGitHub)
        #expect(monitor.work(on: local) == nil)

        answer.yield()
        await check.value
        #expect(monitor.work == nil)
        #expect(monitor.work(on: onGitHub) == nil)
    }

    @Test @MainActor func showsAReadingOnlyWhenItTakesLong() async throws {
        let quick = Project(path: try makeRepo("quick").path)
        let stuck = Project(path: try makeRepo("stuck").path)
        // Git waits for a pipe that nothing writes to until the test does.
        let config = stuck.folder.appending(path: ".git/config")
        let settings = try Data(contentsOf: config)
        try FileManager.default.removeItem(at: config)
        #expect(mkfifo(config.path, 0o600) == 0)
        let monitor = try offlineMonitor()
        let reading = Task { await monitor.refresh([quick, stuck]) }
        while monitor.state(of: quick) == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(monitor.work(on: quick) == nil)
        // Git gives up after 30 seconds, so this ends even when it never shows.
        while monitor.work(on: stuck) == nil, monitor.state(of: stuck) == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(monitor.work(on: stuck) == .readingGit)
        #expect(monitor.work == .readingGit)

        try FileManager.default.moveItem(at: config, to: config.appendingPathExtension("pipe"))
        try settings.write(to: config)
        // Opening it for writing and closing it again ends Git's wait.
        close(open(config.path + ".pipe", O_WRONLY | O_NONBLOCK))
        await reading.value
        #expect(monitor.work == nil)
    }

    @Test func doesNotCallACommitNewWhenTheProjectHasIt() async throws {
        let origin = try makeRepo("origin")
        let copy = try cloneFromGitHub(origin, as: "copy")
        let old = try head(of: copy)
        let status = try await status(copy)
        // Pushed after GitHub answered, so its answer is behind the project's own copy.
        try commit("mine", in: copy)
        try plainGit("update-ref", "refs/remotes/origin/main", "HEAD", in: copy)
        let answer = GitHubAnswer(head: status.head, copy: "refs/remotes/origin/main", commit: old, date: .now)
        #expect(await git.compare(answer, in: copy.path, status) == nil)
    }

    @Test func aProjectCannotSteerTheCheck() async throws {
        let copy = try cloneFromGitHub(try makeRepo("origin"), as: "copy")
        let marker = root.appending(path: "ran").path
        for name in ["core.sshCommand", "core.askPass", "credential.helper", "core.gitProxy", "core.fsmonitor", "remote.origin.uploadpack"] {
            try plainGit("config", name, "touch '\(marker)'; false", in: copy)
        }
        let status = try await status(copy)
        let before = try snapshot(copy)
        let found = try await git.gitHubBranch(of: copy.path, status)
        #expect(found?.branch == GitHubBranch(address: "https://github.com/someone/copy", ref: "refs/heads/main"))
        #expect(found?.copy == "refs/remotes/origin/main")

        for address in ["https://github.com.example.com/a/b", "https://example.com/github.com/a/b"] {
            try plainGit("config", "remote.origin.url", address, in: copy)
            #expect(try await git.gitHubBranch(of: copy.path, status) == nil)
        }
        try plainGit("config", "remote.origin.url", "git@github.com:someone/copy.git", in: copy)
        #expect(!FileManager.default.fileExists(atPath: marker))
        #expect(try snapshot(copy).filter { !$0.key.hasSuffix("config") && $0.key != ".git" } == before.filter { !$0.key.hasSuffix("config") && $0.key != ".git" })
    }

    @Test func skipsABranchThatFollowsALocalOne() async throws {
        let copy = try cloneFromGitHub(try makeRepo("origin"), as: "copy")
        try plainGit("checkout", "-q", "-b", "local", "--track", "main", in: copy)
        #expect(try await git.gitHubBranch(of: copy.path, try await status(copy)) == nil)
    }
}

/// Answers with one commit for every branch, or fails like a Mac that's offline.
private actor FakeGitHub {
    private(set) var asked: [[GitHubBranch]] = []
    private var commit: String?

    init(_ commit: String?) { self.commit = commit }

    func set(_ commit: String?) { self.commit = commit }

    func answer(_ branches: [GitHubBranch]) throws -> [GitHubBranch: String] {
        asked.append(branches)
        guard let commit else { throw GitHub.Failure.unavailable }
        return Dictionary(uniqueKeysWithValues: branches.map { ($0, commit) })
    }
}

struct GitStatusTextTests {
    private func status(_ edit: (inout GitStatus) -> Void) -> GitStatus {
        var status = GitStatus()
        status.head = .branch("main")
        edit(&status)
        return status
    }

    @Test func describesChanges() {
        #expect(GitState.status(status { _ in }).summary == "main · No changes")
        #expect(GitState.status(status { $0.changes = 3; $0.conflicts = 1 }).summary == "main · 3 changes, 1 conflict")
        #expect(GitState.status(status { $0.head = .detached(commit: "abc1234") }).summary == "No branch, at abc1234 · No changes")
    }

    @Test(arguments: [(0, 0, "Up to date"), (2, 0, "2 to push"), (0, 1, "1 to pull"), (2, 1, "2 to push, 1 to pull")])
    func describesTheRemote(ahead: Int, behind: Int, text: String) {
        #expect(status { $0.remote = .compared(upstream: "origin/main", ahead: ahead, behind: behind) }.remoteText == text)
    }

    @Test func shortensTheRemoteWithArrows() {
        func text(_ ahead: Int, _ behind: Int) -> String {
            status { $0.remote = .compared(upstream: "origin/main", ahead: ahead, behind: behind) }.shortRemoteText
        }
        #expect([text(1, 4), text(0, 2), text(3, 0), text(0, 0)] == ["↑1 ↓4", "↓2", "↑3", "Up to date"])
        #expect(status { _ in }.shortRemoteText == "No remote branch")
    }

    @Test func saysWhenItWasLastFetched() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        func text(_ ago: TimeInterval?, short: Bool = false) -> String? {
            status {
                $0.remote = .compared(upstream: "origin/main", ahead: 0, behind: 2)
                $0.lastFetch = ago.map { now.addingTimeInterval(-$0) }
            }.fetchText(now: now, short: short)
        }
        #expect(text(3 * 3600) == "last fetched 3 hours ago")
        #expect(text(3 * 3600, short: true) == "fetched 3h ago")
        #expect(text(26 * 3600) == "last fetched 1 day ago")
        #expect(text(5) == "last fetched just now")
        #expect(text(nil) == "last fetch unknown")
        #expect(status { _ in }.fetchText(now: now) == nil)
    }

    @Test func describesAMissingRemote() {
        #expect(status { _ in }.remoteText == "No remote branch")
        #expect(status { $0.remote = .missing(upstream: "origin/x") }.remoteText == "No copy of origin/x on this Mac")
        #expect(status { $0.hasCommits = false }.remoteText == "No commits yet")
    }
}

struct SyncMarkTests {
    private let now = Date(timeIntervalSince1970: 10_000_000)

    private func status(ahead: Int = 0, behind: Int = 0, changes: Int = 0, fetched hours: Double? = 2) -> GitStatus {
        var status = GitStatus()
        status.head = .branch("main")
        status.remote = .compared(upstream: "origin/main", ahead: ahead, behind: behind)
        status.changes = changes
        status.lastFetch = hours.map { now.addingTimeInterval(-$0 * 3600) }
        return status
    }

    private func words(_ status: GitStatus, _ length: GitStatus.Length = .full) -> String {
        status.words(now: now, length).map(\.text).joined(separator: " · ")
    }

    @Test func aRecentFetchIsNeededToBeSynced() {
        #expect(status(fetched: 23.9).marks(now: now) == [.synced])
        #expect(status(fetched: 24).marks(now: now) == [.oldFetch])
        #expect(status(fetched: nil).marks(now: now) == [.unknown])
        #expect(words(status(fetched: 22)) == "Synced as of 22h ago")
        #expect(words(status(fetched: 0)) == "Synced as of now")
        #expect(words(status(fetched: 72)) == "No changes · fetched 3d ago")
        #expect(words(status(fetched: nil)) == "No changes · last fetch unknown")
        #expect(status().headline(now: now) == "Synced")
        #expect(status(fetched: 72).headline(now: now) == "Last fetch is over a day old")
        #expect(status(fetched: nil).headline(now: now) == "Can’t tell if it’s synced")
    }

    @Test func marksWhatNeedsAttentionHoweverOldTheFetchIs() {
        #expect(status(ahead: 1, fetched: 72).marks(now: now) == [.ahead])
        #expect(status(behind: 3).marks(now: now) == [.behind])
        #expect(status(ahead: 2, behind: 3).marks(now: now) == [.aheadAndBehind])
        #expect(status(changes: 5, fetched: 72).marks(now: now) == [.changes])
        #expect(status(ahead: 2, changes: 4).marks(now: now) == [.changes, .ahead])
        #expect(words(status(ahead: 2, changes: 4)) == "4 changes · 2 to push · fetched 2h ago")
        #expect(words(status(ahead: 2, changes: 4), .short) == "4 changes · ↑2 · fetched 2h ago")
        #expect(words(status(ahead: 2, changes: 4), .shortest) == "4 changes · ↑2 · 2h ago")
        #expect(words(status(ahead: 1, fetched: 0), .shortest) == "↑1 · just now")
        #expect(words(status(ahead: 1, fetched: nil), .shortest) == "↑1 · last fetch unknown")
        #expect(GitState.status(status(ahead: 2, changes: 4)).fullText(now: now) == "main\n4 changes · 2 to push · fetched 2h ago")
        #expect(GitState.notGit.fullText() == "Not a Git project")
        #expect(status(ahead: 2, changes: 4).words(now: now).map(\.needsAttention) == [true, true, false])
        #expect(status(ahead: 1).headline(now: now) == "1 commit to push")
        #expect(status(ahead: 2, behind: 3, changes: 1).headline(now: now) == "1 change, 2 commits to push, 3 to pull")
    }

    @Test func aCheckOnGitHubCountsLikeAFetch() {
        func checked(_ status: GitStatus, hours: Double = 0.1, new: Bool = false) -> GitStatus {
            var status = status
            status.gitHubCheck = .init(date: now.addingTimeInterval(-hours * 3600), hasNewCommits: new)
            return status
        }
        #expect(checked(status(fetched: 72)).marks(now: now) == [.synced])
        #expect(checked(status(fetched: nil)).marks(now: now) == [.synced])
        #expect(checked(status(fetched: nil), hours: 25).marks(now: now) == [.oldFetch])
        #expect(words(checked(status(fetched: 72))) == "Synced as of 6m ago")
        #expect(words(checked(status(ahead: 1, fetched: 72))) == "1 to push · checked 6m ago")
        #expect(words(checked(status(ahead: 1, fetched: 0.05))) == "1 to push · fetched 3m ago")
        #expect(checked(status(fetched: nil)).fetchText(now: now) == "last checked 6 minutes ago")

        #expect(checked(status(), new: true).marks(now: now) == [.behind])
        #expect(checked(status(ahead: 1), new: true).marks(now: now) == [.aheadAndBehind])
        #expect(checked(status(changes: 1), new: true).marks(now: now) == [.changes, .behind])
        #expect(words(checked(status(), new: true)) == "New commits to pull · checked 6m ago")
        #expect(words(checked(status(), new: true), .short) == "New commits · checked 6m ago")
        #expect(words(checked(status(changes: 4), new: true), .short) == "4 changes · ↓ · checked 6m ago")
        #expect(words(checked(status(ahead: 1), new: true)) == "1 to push, new commits to pull · checked 6m ago")
        #expect(words(checked(status(behind: 2), new: true)) == "2 to pull, more on GitHub · checked 6m ago")
        #expect(words(checked(status(ahead: 1, behind: 2), new: true), .short) == "↑1 ↓2+ · checked 6m ago")
        #expect(words(checked(status(ahead: 1), new: true), .short) == "↑1 ↓ · checked 6m ago")
        #expect(checked(status(), new: true).headline(now: now) == "New commits to pull")
        #expect(checked(status(behind: 1, changes: 1), new: true).headline(now: now) == "1 change, 1 commit to pull, more on GitHub")
    }

    @Test func marksABranchThatCannotBeCompared() {
        var none = status()
        none.remote = .none
        #expect(none.marks(now: now) == [.noRemoteBranch])
        #expect(words(none) == "No remote branch")
        none.changes = 2
        #expect(none.marks(now: now) == [.changes, .noRemoteBranch])
        #expect(none.headline(now: now) == "2 changes, no remote branch")

        var detached = none
        detached.changes = 0
        detached.head = .detached(commit: "abc1234")
        #expect(detached.marks(now: now) == [.unknown])

        var missing = status()
        missing.remote = .missing(upstream: "origin/x")
        #expect(missing.marks(now: now) == [.unknown])
        #expect(words(missing) == "No copy of origin/x on this Mac")

        var new = none
        new.hasCommits = false
        #expect(new.marks(now: now) == [.changes])
        new.changes = 0
        #expect(new.marks(now: now) == [])
        #expect(words(new) == "No commits yet")
    }

    @Test func marksAProjectThatCannotBeRead() {
        #expect(GitState.notGit.marks() == [])
        #expect([GitState.unreadable, .folderMissing, .gitNotInstalled].allSatisfy { $0.marks() == [.unknown] })
    }
}
