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
        public let script: String
    }

    public let id: ID
    /// What to call the server in its project, like "dev:api" or "apps/web".
    public let name: String
    /// What Wyskr runs, like "npm run dev".
    public let line: String
    /// What that runs, from the package.json. An approval covers this too, because the line stays the same when a script changes.
    public let scripts: [Script]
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
    private static let skippedFolders: Set = ["node_modules", "dist", "build", "out", "vendor", "target"]

    /// Every server the project says it can start. It reads the package.json in the project's folder and in folders up to
    /// two levels inside it, which is where a website and an API in one project usually sit.
    public static func all(in project: Project) -> [StartCommand] {
        let tool = tool(in: project.folder, Package(in: project.folder)) ?? "npm"
        var commands = commands(in: project.folder, named: "", tool: tool)
        for outer in subfolders(of: project.folder) {
            commands += Self.commands(in: outer, named: outer.lastPathComponent, tool: tool)
            for inner in subfolders(of: outer) {
                commands += Self.commands(in: inner, named: "\(outer.lastPathComponent)/\(inner.lastPathComponent)", tool: tool)
            }
        }
        return commands
    }

    private static func commands(in folder: URL, named place: String, tool projectTool: String) -> [StartCommand] {
        guard let package = Package(in: folder), let scripts = package.scripts else { return [] }
        // Only plain names, so a project's file can't put its own commands into the line.
        var names = scripts.keys.filter { $0 == "dev" || $0.hasPrefix("dev:") && $0.wholeMatch(of: /[A-Za-z0-9:._-]+/) != nil }
        if names.isEmpty, scripts["start"] != nil { names = ["start"] }
        let tool = tool(in: folder, package) ?? projectTool
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { script in
            StartCommand(
                id: ID(folder: folder.path(percentEncoded: false).trimmingSuffix("/"), script: script),
                name: place.isEmpty ? script : script.contains(":") ? "\(place) \(script)" : place,
                line: "\(tool) run \(script)",
                scripts: ["pre" + script, script, "post" + script].compactMap { key in
                    scripts[key].map { Script(name: key, text: $0) }
                }
            )
        }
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
