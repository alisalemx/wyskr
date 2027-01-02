import Foundation

/// A running program that waits for connections from inside one of the projects.
public struct DevServer: Identifiable, Hashable, Sendable {
    /// The process ID with its start time, because macOS reuses process IDs.
    public struct ID: Codable, Hashable, Sendable {
        public let pid: Int32
        /// Microseconds since 1970.
        public let started: UInt64
    }

    public let id: ID
    /// The program's name, like "node".
    public let program: String
    /// The folder it was started in, which is the project's folder or one inside it.
    public let folder: String
    public let addresses: [ServerAddress]
    /// The project's script that started it, when that's certain.
    let script: RunningScript?
}

/// Where a server answers.
public struct ServerAddress: Hashable, Sendable {
    public let host: String
    public let port: UInt16

    public var text: String { "\(host.contains(":") ? "[\(host)]" : host):\(port)" }

    /// Always http, because nothing outside the server says whether it uses https.
    public var url: URL? { URL(string: "http://\(text)") }
}

extension DevServer {
    /// The servers running in each project. Only reads what macOS says about running programs, and never connects to one.
    public static func running(in projects: [Project], commands: [Project.ID: [StartCommand]] = [:]) -> [Project.ID: [DevServer]] {
        projects.isEmpty ? [:] : match(Listener.all { project(for: $0, in: projects) != nil }, to: projects, commands: commands)
    }

    /// The innermost project that holds the folder, so a project inside another one gets its own servers.
    static func project(for folder: String, in projects: [Project]) -> Project? {
        projects
            .filter { $0.contains(folder) }
            .max { $0.path.utf8.count < $1.path.utf8.count }
    }

    static func match(_ listeners: [Listener], to projects: [Project], commands: [Project.ID: [StartCommand]] = [:]) -> [Project.ID: [DevServer]] {
        var found: [Project: [Listener]] = [:]
        for listener in listeners {
            guard let project = project(for: listener.folder, in: projects) else { continue }
            found[project, default: []].append(listener)
        }
        // Projects with nothing but tools have no servers.
        return found.reduce(into: [:]) { result, entry in
            let servers = servers(from: entry.value, in: entry.key, commands: commands[entry.key.id] ?? [])
            if !servers.isEmpty { result[entry.key.id] = servers }
        }
    }

    private static func servers(from listeners: [Listener], in project: Project, commands: [StartCommand]) -> [DevServer] {
        let byPID = Dictionary(listeners.map { ($0.id.pid, $0) }) { first, _ in first }
        // Tools like Wrangler open extra ports for their own parts. Programs started together share a process group.
        let groupsWithMainPort = Set(listeners.filter { $0.sockets.contains { !$0.isHelper } }.map(\.group))

        return listeners.compactMap { listener in
            if listener.isTool(in: project) { return nil }
            let inherited = Set(byPID[listener.parent]?.sockets.map(\.handle) ?? [])
            let addresses = listener.sockets
                .filter { !inherited.contains($0.handle) }
                .filter { !$0.isHelper || !groupsWithMainPort.contains(listener.group) }
                .map(\.address)
            guard !addresses.isEmpty else { return nil }
            return DevServer(
                id: listener.id,
                program: listener.program.name,
                folder: listener.folder,
                addresses: Set(addresses).sorted { ($0.port, $0.host) < ($1.port, $1.host) },
                script: listener.script(from: commands, in: project)
            )
        }
        .sorted { ($0.addresses[0].port, $0.id.pid) < ($1.addresses[0].port, $1.id.pid) }
    }
}
