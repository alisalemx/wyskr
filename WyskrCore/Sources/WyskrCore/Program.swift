import Darwin

/// What a process runs, to tell a project's server from a tool that only works in the project's folder.
struct Program {
    /// Where the program's file is, or empty when macOS doesn't say.
    let path: String
    let arguments: [String]

    var name: String { Self.name(path) ?? "Unknown program" }

    /// AI coding agents. They open a port for their own use, sometimes a fixed one, and stopping one ends its session.
    private static let agents: Set = ["aider", "claude", "codex", "copilot", "cursor-agent", "gemini", "opencode"]

    /// Goes by the command's name too, because an agent's file can be named after its version, or be a script that Node runs.
    /// A program or script from the project itself never counts, whatever its name is.
    func isAgent(outside project: Project) -> Bool {
        guard !project.contains(path) else { return false }
        let script = arguments.dropFirst().first.flatMap { $0.hasPrefix("/") && !project.contains($0) ? $0 : nil }
        return [path, arguments.first, script].compactMap(\.self).contains { command in
            Self.name(command).map { Self.agents.contains($0.hasSuffix(".js") ? String($0.dropLast(3)) : $0) } ?? false
        }
    }

    /// Whether it's a Mac app, like an editor, or one of its helpers. An app built in the project doesn't count.
    /// Python runs from an app inside its own framework, so that doesn't count either.
    func isApp(outside project: Project) -> Bool {
        !project.contains(path) && !path.contains(".framework/")
            && (path.contains(".app/Contents/MacOS/") || path.contains(".app/Contents/Helpers/"))
    }

    private static func name(_ path: String) -> String? {
        path.split(separator: "/").last.map(String.init)
    }
}

extension Program {
    init(of pid: pid_t) {
        self.init(path: RunningProcess.path(of: pid) ?? "", arguments: RunningProcess.arguments(of: pid))
    }
}

extension Listener {
    /// Whether it's a tool working in the project's folder, not a server. An app, or a helper that an app or agent runs for
    /// itself, only counts as one when macOS picked its ports. A server that an agent or editor starts for the person
    /// is normally in a process group of its own, so it still shows.
    func isTool(in project: Project) -> Bool {
        if program.isAgent(outside: project) { return true }
        guard sockets.allSatisfy(\.isHelper) else { return false }
        return program.isApp(outside: project)
            || leader.map { $0.isAgent(outside: project) || $0.isApp(outside: project) } ?? false
    }
}
