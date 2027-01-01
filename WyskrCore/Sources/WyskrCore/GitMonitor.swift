import Foundation
import Observation

/// Every project's Git status. The panel and the window both read it from here.
@MainActor
@Observable
public final class GitMonitor {
    private var states: [Project.ID: GitState] = [:]

    /// Why checking GitHub can't work until the person does something about it. Being offline isn't one of these.
    public enum GitHubProblem: Sendable {
        case notInstalled, notSignedIn
    }

    /// Whether every project was read once. One that's added later doesn't change that.
    public private(set) var hasReadAll = false

    public private(set) var gitHubProblem: GitHubProblem?

    /// What Wyskr is busy with, when it takes long enough to notice.
    public enum Work: Sendable {
        case checkingGitHub, readingGit
    }

    /// The projects that the check on GitHub is about, while it lasts.
    private var checking: Set<Project.ID> = []
    /// The projects whose reading is taking long.
    private var slow: Set<Project.ID> = []

    /// How long Wyskr waits before it asks GitHub again, also when it got no answer.
    static let checkInterval: TimeInterval = 5 * 60

    /// A reading usually takes less than half a second and comes every few seconds, so showing each one would only flicker.
    static let slowReading: Duration = .seconds(1)

    typealias AskGitHub = @Sendable ([GitHubBranch]) async throws -> [GitHubBranch: String]

    @ObservationIgnored private var reading: Set<Project.ID> = []
    @ObservationIgnored private var isChecking = false
    @ObservationIgnored private var lastCheck: Date?
    /// Whether the last check got an answer.
    @ObservationIgnored private var hasAnswer = true
    @ObservationIgnored private var answers: [Project.ID: GitHubAnswer] = [:]
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let askGitHub: AskGitHub

    public convenience init(settings: AppSettings) {
        self.init(settings: settings) { branches in
            guard let gitHub = GitHub.find() else { throw GitHub.Failure.notInstalled }
            return try await gitHub.latestCommits(of: branches)
        }
    }

    init(settings: AppSettings, askGitHub: @escaping AskGitHub) {
        self.settings = settings
        self.askGitHub = askGitHub
    }

    /// Nothing until the project has been read once.
    public func state(of project: Project) -> GitState? {
        states[project.id]
    }

    /// What Wyskr is doing for the project right now.
    public func work(on project: Project) -> Work? {
        if checking.contains(project.id) { return .checkingGitHub }
        return slow.contains(project.id) ? .readingGit : nil
    }

    /// What Wyskr is doing for any project right now.
    public var work: Work? {
        if !checking.isEmpty { return .checkingGitHub }
        return slow.isEmpty ? nil : .readingGit
    }

    /// Reads the projects again and again until the task is cancelled, so it only works while a view needs it.
    public func watch(_ projects: [Project]) async {
        while !Task.isCancelled {
            let duration = await ContinuousClock().measure { await refresh(projects) }
            // On its own, so a slow connection doesn't hold up the next reading.
            Task { await checkGitHub(projects) }
            // Waits longer when reading is slow, so a huge project can't keep the Mac busy.
            try? await Task.sleep(for: max(.seconds(5), duration * 10), tolerance: .seconds(1))
        }
    }

    /// Reads four projects at a time, and shows each one as soon as it's done.
    func refresh(_ projects: [Project]) async {
        // The panel and the window can both be open, and one reading is enough for both.
        // A project that was just added doesn't wait for the others to be done.
        let projects = projects.filter { !reading.contains($0.id) }
        guard !projects.isEmpty else { return }
        reading.formUnion(projects.map(\.id))

        // Turned off means it stops counting too, not only that it stops asking.
        if !settings.checksGitHub { forgetGitHub() }
        let answers = answers
        await withTaskGroup(of: (Project.ID, GitState).self) { group in
            var waiting = projects.makeIterator()
            func readNext() {
                guard let project = waiting.next() else { return }
                group.addTask {
                    let timer = await self.noticeSlowReading(of: project)
                    defer { timer.cancel() }
                    return (project.id, await GitState.read(project, gitHub: answers[project.id]))
                }
            }
            for _ in 0..<4 { readNext() }
            for await (id, state) in group {
                // Setting it only when it changed keeps the views from redrawing every time.
                if states[id] != state { states[id] = state }
                if slow.contains(id) { slow.remove(id) }
                reading.remove(id)
                readNext()
            }
        }
        if !hasReadAll { hasReadAll = true }
    }

    /// Reads every project right now, and asks GitHub too when that's turned on, however recent the last time was.
    /// False when GitHub was asked and there's no answer.
    func refreshNow(_ projects: [Project]) async -> Bool {
        await readAll(projects)
        return await checkGitHub(projects, isAsked: true)
    }

    /// Reads every project from the start. One that's already being read is read again after that, because
    /// something may have changed since that reading began.
    private func readAll(_ projects: [Project]) async {
        var waiting = projects
        while !waiting.isEmpty, !Task.isCancelled {
            let free = waiting.filter { !reading.contains($0.id) }
            if free.isEmpty {
                try? await Task.sleep(for: .milliseconds(50))
            } else {
                waiting.removeAll(where: free.contains)
                await refresh(free)
            }
        }
    }

    private func noticeSlowReading(of project: Project) -> Task<Void, Never> {
        Task {
            try? await Task.sleep(for: Self.slowReading)
            // Cancelled when the reading is done, which can happen just as the wait ends.
            if !Task.isCancelled { slow.insert(project.id) }
        }
    }

    /// Asks GitHub about every project's branch in one go, when that's turned on and the last time was long enough ago.
    /// When the person asked for it, the last time doesn't matter. False when there's no answer.
    @discardableResult
    func checkGitHub(_ projects: [Project], now: Date = .now, isAsked: Bool = false) async -> Bool {
        if isAsked {
            let previous = lastCheck
            while settings.checksGitHub, isChecking || !reading.isEmpty, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
            }
            // One that began in the meantime is just as new.
            guard lastCheck == previous else { return hasAnswer }
        }
        guard settings.checksGitHub, !isChecking, reading.isEmpty else { return true }
        if !isAsked, let lastCheck, abs(now.timeIntervalSince(lastCheck)) < Self.checkInterval { return true }
        isChecking = true
        defer {
            isChecking = false
            if !checking.isEmpty { checking = [] }
        }

        guard let git = Git.find() else { return true }
        var branches: [Project.ID: (head: GitStatus.Head, branch: GitHubBranch, copy: String)] = [:]
        for project in projects {
            guard case .status(let status)? = states[project.id],
                  let found = try? await git.gitHubBranch(of: project.path, status) else { continue }
            branches[project.id] = (status.head, found.branch, found.copy)
            checking.insert(project.id)
        }
        // It may have been turned off while Git was reading.
        guard !branches.isEmpty, settings.checksGitHub else { return true }
        lastCheck = now
        do {
            let commits = try await askGitHub(Array(Set(branches.values.map(\.branch))))
            guard settings.checksGitHub else {
                forgetGitHub()
                return true
            }
            answers = branches.compactMapValues { item in
                commits[item.branch].map { GitHubAnswer(head: item.head, copy: item.copy, commit: $0, date: now) }
            }
            hasAnswer = true
            if gitHubProblem != nil { gitHubProblem = nil }
        } catch {
            hasAnswer = false
            // Offline or refused, so the last answers stay with their own date.
            let problem: GitHubProblem? = switch error as? GitHub.Failure {
            case .notInstalled: .notInstalled
            case .notSignedIn: .notSignedIn
            case .unavailable, nil: nil
            }
            if gitHubProblem != problem { gitHubProblem = problem }
            return false
        }
        await readAll(projects)
        return true
    }

    private func forgetGitHub() {
        answers = [:]
        lastCheck = nil
        if gitHubProblem != nil { gitHubProblem = nil }
    }
}
