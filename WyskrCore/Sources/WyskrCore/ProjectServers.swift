/// One line in a project's list of servers.
public enum ServerItem: Identifiable {
    case ready(StartCommand)
    case run(ServerRun)
    case outside(DevServer)

    /// The same before and after a start, so the line keeps its place in the project.
    public var id: String {
        switch self {
        case .ready(let command): "\(command.id.script) \(command.id.folder)"
        case .run(let run): "\(run.command.id.script) \(run.command.id.folder)"
        case .outside(let server): "\(server.id.pid) \(server.id.started)"
        }
    }

    public var name: String {
        switch self {
        case .ready(let command): command.name
        case .run(let run): run.command.name
        case .outside(let server): server.program
        }
    }
}

/// Which part of the list a project belongs in, in the order they're shown.
public enum ProjectActivity: CaseIterable, Sendable {
    /// A server closed by itself, and nothing else is running.
    case closed
    case running
    case idle
}

extension ServerRunner {
    /// Every server the project has, each once.
    public func items(in project: Project) -> [ServerItem] {
        let outside = outsideServers(in: project)
        let runs = runs(in: project)
        var commands = monitor.commands(in: project)
        // A project's only server is most likely the one that's already running outside Wyskr.
        if commands.count == 1, runs.isEmpty, !outside.isEmpty { commands = [] }
        let known = Set(commands.map(\.id))
        return commands.map { command in runs.first { $0.command.id == command.id }.map(ServerItem.run) ?? .ready(command) }
            // Still running, but no longer in the project's package.json.
            + runs.filter { !known.contains($0.command.id) }.map(ServerItem.run)
            + outside.map(ServerItem.outside)
    }

    public func activity(of project: Project) -> ProjectActivity {
        let runs = runs(in: project)
        if runs.contains(where: { !$0.hasEnded }) || !outsideServers(in: project).isEmpty { return .running }
        return runs.isEmpty ? .idle : .closed
    }
}
