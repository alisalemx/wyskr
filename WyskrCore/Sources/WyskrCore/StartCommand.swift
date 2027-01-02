import Foundation

/// A command that starts one of a project's servers, with the project's own scripts it runs.
public struct StartCommand: Codable, Hashable, Sendable, Identifiable {
    public struct Script: Codable, Hashable, Sendable {
        public let name: String
        public let text: String
    }

    /// Which server it is. It stays the same when what the script runs changes.
    public struct ID: Codable, Hashable, Sendable {
        /// The folder of the package.json, which is the project's folder or one inside it.
        public let folder: String
        /// The script's name, or the whole line when the person typed one.
        public let script: String
    }

    public let id: ID
    /// What to call the server in its project, like "dev:api" or "apps/web".
    public let name: String
    /// What Wyskr runs, like "npm run dev".
    public let line: String
    /// What that runs, from the package.json. An approval covers this too, because the line stays the same when a script changes.
    public let scripts: [Script]

    /// Whether the person typed it, and it's more than one of the project's scripts.
    public var isTyped: Bool { id.script == line }
}

extension StartCommand {
    private struct Package: Decodable {
        let scripts: [String: String]?
        let packageManager: String?

        init?(in folder: URL) {
            guard let data = try? Data(contentsOf: folder.appending(path: "package.json")),
                  let package = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
            self = package
        }
    }

    private static let tools = ["npm", "pnpm", "yarn", "bun"]
    private static let lockFiles = [
        ("package-lock.json", "npm"), ("pnpm-lock.yaml", "pnpm"), ("yarn.lock", "yarn"), ("bun.lock", "bun"), ("bun.lockb", "bun"),
    ]
    /// Only plain names, so a project's file can't put its own commands into the line.
    private static var plainName: Regex<Substring> { /[A-Za-z0-9_][A-Za-z0-9:._-]*/ }
    private static let skippedFolders: Set = ["node_modules", "dist", "build", "out", "vendor", "target"]

    /// Every server the project says it can start, and the one the person set. It reads the package.json in the project's
    /// folder and in folders up to two levels inside it, which is where a website and an API in one project usually sit.
    static func all(in project: Project, set line: String? = nil) -> [StartCommand] {
        all(in: project, set: line, found: found(in: project))
    }

    static func all(in project: Project, set line: String?, found: [StartCommand]) -> [StartCommand] {
        let own = line.map { command(for: $0, in: project) }
        return (own.map { [$0] } ?? []) + found.filter { $0.id != own?.id }
    }

    /// Every script in the project's own package.json, for the person to pick from.
    public static func scripts(in project: Project) -> [StartCommand] {
        guard let package = Package(in: project.folder), let scripts = package.scripts else { return [] }
        let tool = tool(in: project.folder, package) ?? "npm"
        return scripts.keys.filter { $0.wholeMatch(of: plainName) != nil }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { command(running: $0, in: project.folder, named: "", tool: tool, scripts) }
    }

    /// The command for a line the person set. One that only runs a script is the same as a script Wyskr finds itself.
    static func command(for line: String, in project: Project) -> StartCommand {
        let own = Package(in: project.folder)?.scripts ?? [:]
        if let match = line.wholeMatch(of: /(npm|pnpm|yarn|bun) run ([A-Za-z0-9_][A-Za-z0-9:._-]*)/), own[String(match.2)] != nil {
            return command(running: String(match.2), in: project.folder, named: "", tool: String(match.1), own)
        }
        let words = line.split { $0.isWhitespace || "\"'=;&|()".contains($0) }.map(String.init)
        // Any script the line names, also in a folder it names, so a change to one of them asks again.
        var scripts: [Script] = []
        if words.contains(where: tools.contains) {
            scripts = Self.scripts(named: words, in: own)
            var seen: Set<String> = []
            for word in words {
                let word = word.hasPrefix(project.path + "/") ? String(word.dropFirst(project.path.count + 1)) : word
                let parts = word.split(separator: "/").filter { $0 != "." }
                let place = parts.joined(separator: "/")
                guard !word.hasPrefix("/"), !parts.isEmpty, !parts.contains(".."), seen.insert(place).inserted,
                      let inner = Package(in: project.folder.appending(path: place))?.scripts else { continue }
                scripts += Self.scripts(named: words, in: inner).map { Script(name: "\($0.name) in \(place)", text: $0.text) }
            }
        }
        return StartCommand(id: ID(folder: project.path, script: line), name: line, line: line, scripts: scripts)
    }

    private static func scripts(named words: [String], in scripts: [String: String]) -> [Script] {
        var seen: Set<String> = []
        return words.filter { scripts[$0] != nil }.flatMap { ["pre" + $0, $0, "post" + $0] }.compactMap { key in
            seen.insert(key).inserted ? scripts[key].map { Script(name: key, text: $0) } : nil
        }
    }

    /// The servers the project says it can start. It names each folder right before it looks there.
    static func found(in project: Project, lookingIn: (URL) -> Void = { _ in }) -> [StartCommand] {
        lookingIn(project.folder)
        let tool = tool(in: project.folder, Package(in: project.folder)) ?? "npm"
        var commands = commands(in: project.folder, named: "", tool: tool)
        for outer in subfolders(of: project.folder) {
            lookingIn(outer)
            commands += Self.commands(in: outer, named: outer.lastPathComponent, tool: tool)
            for inner in subfolders(of: outer) {
                lookingIn(inner)
                commands += Self.commands(in: inner, named: "\(outer.lastPathComponent)/\(inner.lastPathComponent)", tool: tool)
            }
        }
        return commands
    }

    private static func commands(in folder: URL, named place: String, tool projectTool: String) -> [StartCommand] {
        guard let package = Package(in: folder), let scripts = package.scripts else { return [] }
        var names = scripts.keys.filter { $0 == "dev" || $0.hasPrefix("dev:") && $0.wholeMatch(of: plainName) != nil }
        if names.isEmpty, scripts["start"] != nil { names = ["start"] }
        let tool = tool(in: folder, package) ?? projectTool
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { command(running: $0, in: folder, named: place, tool: tool, scripts) }
    }

    private static func command(
        running script: String, in folder: URL, named place: String, tool: String, _ scripts: [String: String]
    ) -> StartCommand {
        StartCommand(
            id: ID(folder: folder.path(percentEncoded: false).trimmingSuffix("/"), script: script),
            name: place.isEmpty ? script : script.contains(":") ? "\(place) \(script)" : place,
            line: "\(tool) run \(script)",
            scripts: Self.scripts(named: [script], in: scripts)
        )
    }

    private static func tool(in folder: URL, _ package: Package?) -> String? {
        tools.first { package?.packageManager?.hasPrefix($0 + "@") == true }
            ?? lockFiles.first { FileManager.default.fileExists(atPath: folder.appending(path: $0.0).path) }?.1
    }

    /// Links are left out, because they can lead outside the project.
    private static func subfolders(of folder: URL) -> [URL] {
        let contents = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)
        return (contents ?? [])
            .filter {
                !skippedFolders.contains($0.lastPathComponent)
                    && (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
}

private extension String {
    func trimmingSuffix(_ suffix: String) -> String {
        count > suffix.count && hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
    }
}
