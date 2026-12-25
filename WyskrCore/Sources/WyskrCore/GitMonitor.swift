import Foundation
import Observation

/// Every project's Git status. The panel and the window both read it from here.
@MainActor
@Observable
public final class GitMonitor {
    private var states: [Project.ID: GitState] = [:]

    @ObservationIgnored private var isReading = false

    public init() {}

    /// Nothing until the project has been read once.
    public func state(of project: Project) -> GitState? {
        states[project.id]
    }

    /// Reads the projects again and again until the task is cancelled, so it only works while a view needs it.
    public func watch(_ projects: [Project]) async {
        while !Task.isCancelled {
            let duration = await ContinuousClock().measure { await refresh(projects) }
            // Waits longer when reading is slow, so a huge project can't keep the Mac busy.
            try? await Task.sleep(for: max(.seconds(5), duration * 10), tolerance: .seconds(1))
        }
    }

    /// Reads four projects at a time, and shows each one as soon as it's done.
    func refresh(_ projects: [Project]) async {
        // The panel and the window can both be open, and one reading is enough for both.
        guard !isReading else { return }
        isReading = true
        defer { isReading = false }

        await withTaskGroup(of: (Project.ID, GitState).self) { group in
            var waiting = projects.makeIterator()
            func readNext() {
                guard let project = waiting.next() else { return }
                group.addTask { (project.id, await GitState.read(project)) }
            }
            for _ in 0..<4 { readNext() }
            for await (id, state) in group {
                // Setting it only when it changed keeps the views from redrawing every time.
                if states[id] != state { states[id] = state }
                readNext()
            }
        }
    }
}
