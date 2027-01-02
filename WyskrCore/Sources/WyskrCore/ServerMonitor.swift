import Foundation
import Observation

/// The one list of running servers. It looks again every two seconds, because macOS doesn't announce when a port opens.
@MainActor
@Observable
public final class ServerMonitor {
    private var servers: [Project.ID: [DevServer]] = [:]

    private var commands: [Project.ID: [StartCommand]] = [:]
    private var looked: Set<Project.ID> = []

    @ObservationIgnored let store: ProjectStore
    @ObservationIgnored private let found = FoundCommands()
    @ObservationIgnored private var looks = 0
    @ObservationIgnored private var shownLook = 0
    @ObservationIgnored private var loop: Task<Void, Never>?

    public init(store: ProjectStore) {
        self.store = store
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.look()
                try? await Task.sleep(for: .seconds(2), tolerance: .milliseconds(500))
            }
        }
    }

    /// The project's commands as they are on disk right now.
    func currentCommands(in project: Project) -> [StartCommand] {
        StartCommand.all(in: project, set: store.startCommands[project.id])
    }

    /// Looks right now instead of at the next turn.
    public func look() async {
        looks += 1
        let thisLook = looks
        let projects = store.projects, set = store.startCommands, found = found
        let (servers, commands) = await Task.detached(priority: .utility) {
            let found = found.commands(in: projects)
            let commands = Dictionary(projects.map {
                ($0.id, StartCommand.all(in: $0, set: set[$0.id], found: found[$0.id] ?? []))
            }) { first, _ in first }
            return (DevServer.running(in: projects, commands: commands), commands)
        }.value
        // Two looks can overlap, and the older one mustn't replace the newer one.
        guard thisLook > shownLook else { return }
        shownLook = thisLook
        // Setting them only when they changed keeps the views from redrawing every two seconds.
        if servers != self.servers { self.servers = servers }
        if commands != self.commands { self.commands = commands }
        let looked = Set(projects.map(\.id))
        if looked != self.looked { self.looked = looked }
    }

    deinit {
        loop?.cancel()
    }

    /// Whether any project has a server running.
    public var isAnyRunning: Bool {
        servers.values.contains { !$0.isEmpty }
    }

    /// Whether the project's servers are known. Until then, having none doesn't mean anything.
    public func hasLooked(at project: Project) -> Bool {
        looked.contains(project.id)
    }

    /// Lowest port first.
    public func servers(in project: Project) -> [DevServer] {
        servers[project.id] ?? []
    }

    /// The servers Wyskr knows how to start in the project.
    public func commands(in project: Project) -> [StartCommand] {
        commands[project.id] ?? []
    }
}
