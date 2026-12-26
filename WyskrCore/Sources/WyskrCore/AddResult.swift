import Foundation

/// What Wyskr found in the folders someone picked, and what it did with them.
public struct AddResult: Equatable, Sendable {
    /// Projects that weren't in the list before.
    public internal(set) var added: Set<Project> = []
    /// Projects that already were.
    public internal(set) var alreadyListed: Set<Project> = []
    /// The folders whose new Git projects show up by themselves from now on.
    public internal(set) var watched: Set<ParentFolder> = []
    /// Picked folders with no project in them. They weren't added.
    public internal(set) var empty: Set<Project> = []
    /// Picked folders that Wyskr couldn't open.
    public internal(set) var unreadable: Set<Project> = []
    /// Picked projects with other Git projects directly inside, which weren't added.
    public internal(set) var inside: [ParentFolder: Set<Project>] = [:]
    /// Picked folders that were too big to search to the end.
    public internal(set) var tooBig: Set<ParentFolder> = []
    public internal(set) var leftOutPersonalFolders = false

    /// Something the person can still choose to add.
    public enum Offer: Equatable, Sendable {
        case projectsInside([ParentFolder], count: Int)
        case emptyFolders([Project])
    }

    public var offer: Offer? {
        if !inside.isEmpty {
            return .projectsInside(inside.keys.sorted { $0.path < $1.path }, count: insideCount)
        }
        return empty.isEmpty ? nil : .emptyFolders(empty.sorted { $0.path < $1.path })
    }

    private var insideCount: Int { inside.values.reduce(into: Set()) { $0.formUnion($1) }.count }

    /// Whether the list says it all, because every folder picked was a new project itself.
    public var speaksForItself: Bool {
        var plain = AddResult()
        plain.added = added
        return !added.isEmpty && self == plain
    }

    public var title: String {
        if let only = added.first {
            return added.count == 1 ? "Added “\(only.name)”" : "Added \(added.count) projects"
        }
        if let only = alreadyListed.first {
            return alreadyListed.count == 1
                ? "“\(only.name)” is already in the list" : "All \(alreadyListed.count) projects are already in the list"
        }
        if empty.isEmpty, tooBig.isEmpty, !unreadable.isEmpty { return "Couldn’t open \(Self.names(unreadable))" }
        return "No projects found"
    }

    /// One short line for each thing worth knowing.
    public var details: [String] {
        var lines: [String] = []
        if !added.isEmpty, !alreadyListed.isEmpty {
            lines.append("\(alreadyListed.count) more \(alreadyListed.count == 1 ? "was" : "were") already in the list.")
        }
        if let only = watched.first {
            let folders = watched.count == 1 ? only.displayPath : Self.names(watched, by: \.name)
            lines.append("Wyskr watches \(folders), so new Git projects there show up by themselves.")
        }
        if !empty.isEmpty {
            lines.append("Wyskr looked for Git projects and a package.json in \(Self.names(empty)). You can still add \(empty.count == 1 ? "it as a project" : "them as projects").")
        }
        for (folder, projects) in inside.sorted(by: { $0.key.path < $1.key.path }) {
            let names = projects.count > 3 ? "\(projects.count) other Git projects" : Self.names(projects, by: \.name)
            lines.append("“\(folder.name)” also has \(names) inside it.")
        }
        if !tooBig.isEmpty {
            lines.append("\(Self.names(tooBig)) is too big to search to the end. Add a folder closer to your projects to find the rest.")
        }
        if leftOutPersonalFolders {
            lines.append("Wyskr skipped personal folders, like Desktop and Documents. If your projects are in one, add that folder.")
        }
        if !unreadable.isEmpty {
            lines.append("Wyskr couldn’t open \(Self.names(unreadable)). Check that you can open it in Finder, then add it again.")
        }
        return lines
    }

    /// Up to three folders, and a count after that.
    private static func names<Item: Folder>(_ folders: Set<Item>, by name: (Item) -> String = \.displayPath) -> String {
        folders.count > 3 ? "\(folders.count) folders" : folders.sorted { $0.path < $1.path }.map(name).formatted(.list(type: .and))
    }
}
