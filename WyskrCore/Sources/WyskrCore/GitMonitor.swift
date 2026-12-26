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

    public private(set) var gitHubProblem: GitHubProblem?

    /// How long Wyskr waits before it asks GitHub again, also when it got no answer.
    static let checkInterval: TimeInterval = 5 * 60

    typealias AskGitHub = @Sendable ([GitHubBranch]) async throws -> [GitHubBranch: String]

    @ObservationIgnored private var reading: Set<Project.ID> = []
    @ObservationIgnored private var isChecking = false
    @ObservationIgnored private var lastCheck: Date?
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
                group.addTask { (project.id, await GitState.read(project, gitHub: answers[project.id])) }
            }
            for _ in 0..<4 { readNext() }
            for await (id, state) in group {
                // Setting it only when it changed keeps the views from redrawing every time.
                if states[id] != state { states[id] = state }
                reading.remove(id)
                readNext()
            }
        }
    }

    /// Asks GitHub about every project's branch in one go, when that's turned on and the last time was long enough ago.
    func checkGitHub(_ projects: [Project], now: Date = .now) async {
        guard settings.checksGitHub, !isChecking, reading.isEmpty else { return }
        if let lastCheck, abs(now.timeIntervalSince(lastCheck)) < Self.checkInterval { return }
        isChecking = true
        defer { isChecking = false }

        guard let git = Git.find() else { return }
        var branches: [Project.ID: (head: GitStatus.Head, branch: GitHubBranch, copy: String)] = [:]
        for project in projects {
            guard case .status(let status)? = states[project.id],
                  let found = try? await git.gitHubBranch(of: project.path, status) else { continue }
            branches[project.id] = (status.head, found.branch, found.copy)
        }
        // It may have been turned off while Git was reading.
        guard !branches.isEmpty, settings.checksGitHub else { return }
        lastCheck = now
        do {
            let commits = try await askGitHub(Array(Set(branches.values.map(\.branch))))
            guard settings.checksGitHub else { return forgetGitHub() }
            answers = branches.compactMapValues { item in
                commits[item.branch].map { GitHubAnswer(head: item.head, copy: item.copy, commit: $0, date: now) }
            }
            if gitHubProblem != nil { gitHubProblem = nil }
        } catch {
            // Offline or refused, so the last answers stay with their own date.
            let problem: GitHubProblem? = switch error as? GitHub.Failure {
            case .notInstalled: .notInstalled
            case .notSignedIn: .notSignedIn
            case .unavailable, nil: nil
            }
            if gitHubProblem != problem { gitHubProblem = problem }
            return
        }
        await refresh(projects)
    }

    private func forgetGitHub() {
        answers = [:]
        lastCheck = nil
        if gitHubProblem != nil { gitHubProblem = nil }
    }
}
