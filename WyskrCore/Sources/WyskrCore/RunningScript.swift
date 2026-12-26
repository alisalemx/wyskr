/// One of the project's scripts, started outside Wyskr, that a running server came from.
public struct RunningScript: Hashable, Sendable {
    /// The package manager that runs the script. Everything the script started is under it.
    let id: DevServer.ID
    let command: StartCommand
}

extension Listener {
    /// The script that started this server, or nothing when that isn't certain, because a wrong name could make someone
    /// stop the wrong server. When a script ran another one, like "dev" running "dev:api", it's the first one.
    /// It never looks past an app or a coding agent, because those start servers for other reasons.
    func script(from commands: [StartCommand], in project: Project) -> RunningScript? {
        var found: RunningScript?
        var child = (program: program, folder: folder)
        for ancestor in ancestors {
            if ancestor.program.isAgent(outside: project) || ancestor.program.isApp(outside: project) { break }
            if let name = ancestor.program.scriptItRuns,
               let command = Self.command(named: name, runIn: ancestor.folder, as: child, from: commands) {
                found = RunningScript(id: ancestor.id, command: command)
            }
            child = (ancestor.program, ancestor.folder)
        }
        return found
    }

    /// Finds the command by its name and folder. The package manager's own folder isn't enough, because
    /// `npm run dev -w web` runs a script from another folder and only ever shows up as "npm run dev".
    private static func command(
        named name: String, runIn folder: String, as child: (program: Program, folder: String), from commands: [StartCommand]
    ) -> StartCommand? {
        let named = commands.filter { $0.id.script == name }
        guard let text = child.program.shellText else {
            // The script's program took the shell's place, so both folders have to agree.
            return named.first { $0.id.folder == folder && $0.id.folder == child.folder }
        }
        let matches = named.filter { command in
            (command.id.folder == folder || command.id.folder == child.folder)
                // Anything typed after the script's name is added to its end.
                && command.scripts.contains { text == $0.text || text.hasPrefix($0.text + " ") }
        }
        return matches.count == 1 ? matches[0] : nil
    }
}

extension Program {
    /// The script's name when this is a package manager running one, like "dev:api" for `npm run dev:api`.
    var scriptItRuns: String? {
        // npm replaces its arguments with one line that says what it's running.
        var words = arguments.first.map { $0.contains(" ") ? $0.split(separator: " ").map(String.init) : arguments } ?? []
        if words.first.flatMap(Self.name) == "node" { words.removeFirst() }
        guard let file = words.first.flatMap(Self.name) else { return nil }
        let tool = file.replacing(/\.[cm]?js$/, with: "")
        // Yarn's file can have its version in its name.
        guard ["npm", "npm-cli", "pnpm", "yarn", "bun"].contains(tool) || tool.hasPrefix("yarn-") else { return nil }
        words.removeFirst()
        if words.first == "run" || words.first == "run-script" { return words.dropFirst().first }
        // Only npm needs "run" before every name but "start".
        return tool.hasPrefix("npm") && words.first != "start" ? nil : words.first
    }

    /// What a shell was given to run, for `sh -c`.
    var shellText: String? {
        guard arguments.count > 2, arguments[1] == "-c",
              ["sh", "bash", "zsh", "dash"].contains(Self.name(arguments[0])) else { return nil }
        return arguments[2]
    }
}
