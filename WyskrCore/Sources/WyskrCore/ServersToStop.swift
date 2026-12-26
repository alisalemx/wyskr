/// Every running server in some projects, to stop them together.
public struct ServersToStop {
    public struct Outside: Identifiable, Hashable, Sendable {
        public let run: OutsideRun
        public let project: Project
        public var id: DevServer.ID { run.id }
    }

    /// The ones Wyskr started.
    public internal(set) var own: [ServerRun] = []
    /// The ones it didn't, which only stop after the person said yes to exactly these.
    public internal(set) var outside: [Outside] = []

    public var count: Int { own.count + outside.count }
}

extension ServerRunner {
    /// What's running in the projects, without what's already closing.
    public func serversToStop(in projects: [Project]) -> ServersToStop {
        var servers = ServersToStop()
        for project in projects {
            servers.own += runs(in: project).filter { $0.state == .running }
            servers.outside += outsideRuns(in: project).filter { !isClosing($0) }.map { .init(run: $0, project: project) }
        }
        return servers
    }

    /// Stops them all at the same time, and says which outside ones are still there. Like `stopOutside`, call it only after
    /// the person said yes to every outside server in it.
    public func stop(_ servers: ServersToStop) async -> [(server: ServersToStop.Outside, result: StopResult)] {
        let results = await withTaskGroup(of: (DevServer.ID, StopResult)?.self) { group in
            for run in servers.own {
                group.addTask { await self.stop(run); return nil }
            }
            for server in servers.outside {
                group.addTask { (server.id, await self.stopOutside(server.run, in: server.project)) }
            }
            var results: [DevServer.ID: StopResult] = [:]
            for await case let (id, result)? in group { results[id] = result }
            return results
        }
        return servers.outside.compactMap { server in
            switch results[server.id] {
            case .stillRunning?: (server, .stillRunning)
            // One that closed in the meantime is what the person wanted. One that changed is still running, and nobody said yes to that.
            case .changed? where outsideRuns(in: server.project).contains { $0.name == server.run.name && $0.folder == server.run.folder }:
                (server, .changed)
            default: nil
            }
        }
    }
}
