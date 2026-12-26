/// Something that was started outside Wyskr: one of the project's scripts with every server it started, or one server
/// when Wyskr can't tell which script it came from.
public struct OutsideRun: Identifiable, Hashable, Sendable {
    let script: RunningScript?
    /// Never empty, and lowest port first.
    public internal(set) var servers: [DevServer]

    public var id: DevServer.ID { script?.id ?? servers[0].id }
    public var isScript: Bool { script != nil }
    /// The script's name in its project, like "dev:api", or the program's, like "node".
    public var name: String { script?.command.name ?? servers[0].program }
    public var folder: String { script?.command.id.folder ?? servers[0].folder }
}

/// One line in a project's list of servers.
public enum ServerItem: Identifiable {
    case ready(StartCommand)
    case run(ServerRun)
    case outside(OutsideRun)
    /// The scripts that aren't running, folded into one line.
    case choice([StartCommand])

    /// The same before and after a start, so the line keeps its place in the project.
    public var id: String {
        switch self {
        case .ready(let command): "\(command.id.script) \(command.id.folder)"
        case .run(let run): "\(run.command.id.script) \(run.command.id.folder)"
        case .outside(let run): "\(run.id.pid) \(run.id.started)"
        case .choice: "choice"
        }
    }

    public var name: String {
        switch self {
        case .ready(let command): command.name
        case .run(let run): run.command.name
        case .outside(let run): run.name
        case .choice: "Start…"
        }
    }
}

/// Which part of the list a project belongs in, in the order they're shown.
public enum ProjectGroup: CaseIterable, Sendable {
    /// A server closed by itself, and nothing else is running.
    case closed
    case running
    /// Pinned, with nothing running.
    case pinned
    case idle
}

extension ServerRunner {
    /// Every server the project has, each once.
    public func items(in project: Project) -> [ServerItem] {
        let outside = outsideRuns(in: project)
        let unknown = outside.filter { !$0.isScript }
        let runs = runs(in: project)
        var commands = monitor.commands(in: project)
        // A project's only server is most likely the one that's already running outside Wyskr.
        if commands.count == 1, runs.isEmpty, !unknown.isEmpty { commands = [] }
        let known = Set(commands.map(\.id))

        var ready: [StartCommand] = []
        var items = commands.flatMap { command in
            let running = runs.filter { $0.command.id == command.id }.map(ServerItem.run)
                + outside.filter { $0.script?.command.id == command.id }.map(ServerItem.outside)
            if running.isEmpty { ready.append(command) }
            return running.isEmpty ? [.ready(command)] : running
        }
        // Still running, but no longer in the project's package.json, or no longer its start command.
        items += runs.filter { !known.contains($0.command.id) }.map(ServerItem.run)
        items += unknown.map(ServerItem.outside)

        // One of these may be what's already running, so they don't each get a line that looks like a stopped server.
        if !ready.isEmpty, !unknown.isEmpty || !outside.isEmpty && ready.count > 1 {
            items.removeAll { if case .ready = $0 { true } else { false } }
            items.append(.choice(ready))
        }
        return items
    }

    /// A pin only counts while nothing is running, because what's running always goes first.
    public func group(of project: Project) -> ProjectGroup {
        let runs = runs(in: project)
        if runs.contains(where: { !$0.hasEnded }) || !outsideServers(in: project).isEmpty { return .running }
        guard runs.isEmpty else { return .closed }
        return monitor.store.isPinned(project) ? .pinned : .idle
    }

    /// The projects in their groups, without the groups that have none.
    public func groups(of projects: [Project]) -> [(kind: ProjectGroup, projects: [Project])] {
        let groups = Dictionary(grouping: projects, by: group)
        return ProjectGroup.allCases.compactMap { kind in groups[kind].map { (kind, $0) } }
    }
}
