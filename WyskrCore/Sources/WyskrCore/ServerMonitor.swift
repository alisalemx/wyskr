import Foundation
import Observation

/// The one list of running servers. It looks again every two seconds, because macOS doesn't announce when a port opens.
@MainActor
@Observable
public final class ServerMonitor {
    private var servers: [Project.ID: [DevServer]] = [:]

    @ObservationIgnored private var loop: Task<Void, Never>?

    public init(store: ProjectStore) {
        loop = Task { [weak self] in
            while !Task.isCancelled {
                let projects = store.projects
                let found = await Task.detached(priority: .utility) { DevServer.running(in: projects) }.value
                guard let self else { return }
                // Setting it only when it changed keeps the views from redrawing every two seconds.
                if found != self.servers { self.servers = found }
                try? await Task.sleep(for: .seconds(2), tolerance: .milliseconds(500))
            }
        }
    }

    deinit {
        loop?.cancel()
    }

    /// Whether any project has a server running.
    public var isAnyRunning: Bool {
        servers.values.contains { !$0.isEmpty }
    }

    /// Lowest port first.
    public func servers(in project: Project) -> [DevServer] {
        servers[project.id] ?? []
    }
}
