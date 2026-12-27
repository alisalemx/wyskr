import Foundation
import Observation

/// The one list of projects. The panel, the window, and every feature read it from here.
///
/// A project gets in by itself, or because it's a Git project directly inside a parent folder. `addWhatever` works out which.
@MainActor
@Observable
public final class ProjectStore {
    static let projectsKey = "projects"
    static let parentFoldersKey = "parentFolders"
    static let foundKey = "foundProjects"
    static let startCommandsKey = "startCommands"
    static let pinnedKey = "pinnedProjects"

    /// Sorted by name, the way Finder sorts.
    public private(set) var projects: [Project]
    public private(set) var parentFolders: [ParentFolder]
    /// False until every parent folder has been searched once, so nobody sees "No projects" too early.
    public var hasSearched: Bool { searched.isSuperset(of: parentFolders) }

    /// What the person set to start a project, by the project's path. It's only ever saved here, never in the project.
    public private(set) var startCommands: [Project.ID: String]

    /// The paths of the pinned projects. Like a start command, a pin stays when its project leaves the list, because a drive
    /// may only be disconnected for now.
    private var pinned: Set<Project.ID>

    private var searched: Set<ParentFolder> = []

    private var added: Set<Project>
    @ObservationIgnored private var found: Set<Project>
    @ObservationIgnored private let defaults: UserDefaults

    /// Keeps a folder that's missing, because it may be on a drive that isn't connected.
    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let added = Set((defaults.stringArray(forKey: Self.projectsKey) ?? []).map(Project.init(path:)))
        let parents = Set((defaults.stringArray(forKey: Self.parentFoldersKey) ?? []).map(ParentFolder.init(path:)))
        // What the last search found, so the names show right away. The next search corrects it.
        let found = Set((defaults.stringArray(forKey: Self.foundKey) ?? []).map(Project.init(path:)))
            .filter { parents.contains(Self.parent(of: $0)) }
        startCommands = defaults.dictionary(forKey: Self.startCommandsKey) as? [String: String] ?? [:]
        pinned = Set(defaults.stringArray(forKey: Self.pinnedKey) ?? [])
        self.added = added
        self.found = found
        projects = Self.sorted(added.union(found))
        parentFolders = Self.sorted(parents)
    }

    /// Adds the folders that exist and aren't in the list yet. Anything else is skipped.
    public func add(_ folders: [URL]) {
        let updated = added.union(folders.compactMap(FolderSearch.path(of:)).map(Project.init(path:)))
        guard updated != added else { return }
        added = updated
        save()
        updateProjects()
    }

    /// Sets how the project's server starts, or forgets it when there's nothing in the line. It doesn't start anything.
    public func setStartCommand(_ line: String?, for project: Project) {
        let line = line?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        startCommands[project.id] = line.isEmpty ? nil : line
        defaults.set(startCommands, forKey: Self.startCommandsKey)
    }

    public func isPinned(_ project: Project) -> Bool {
        pinned.contains(project.id)
    }

    /// Keeps the project near the top of the list, or stops doing that. It's only saved here, never in the project.
    public func setPinned(_ isPinned: Bool, for project: Project) {
        setPinned(isPinned, for: [project])
    }

    public func setPinned(_ isPinned: Bool, for projects: [Project]) {
        if isPinned { pinned.formUnion(projects.map(\.id)) } else { pinned.subtract(projects.map(\.id)) }
        defaults.set(pinned.sorted(), forKey: Self.pinnedKey)
    }

    /// Whether the project was added by itself. One found in a parent folder leaves with that folder.
    public func canRemove(_ project: Project) -> Bool {
        added.contains(project)
    }

    /// The parent folder the project was found in, if it was.
    public func parentFolder(of project: Project) -> ParentFolder? {
        guard found.contains(project) else { return nil }
        let parent = Self.parent(of: project)
        return parentFolders.contains(parent) ? parent : nil
    }

    /// The folder's name, or its path when another watched folder has the same name.
    public func title(of parent: ParentFolder) -> String {
        let isShared = parentFolders.contains { $0 != parent && $0.name.caseInsensitiveCompare(parent.name) == .orderedSame }
        return isShared ? parent.displayPath : parent.name
    }

    /// The watched folders in the order of their headings, by what each one says.
    var parentFoldersByTitle: [ParentFolder] {
        parentFolders.map { (folder: $0, title: title(of: $0)) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            .map(\.folder)
    }

    private static func parent(of project: Project) -> ParentFolder {
        ParentFolder(path: (project.path as NSString).deletingLastPathComponent)
    }

    /// The projects that leave the list with the folder, which leaves out any that were also added by themselves.
    public func projectsLeaving(with parent: ParentFolder) -> [Project] {
        projects.filter { !added.contains($0) && parentFolder(of: $0) == parent }
    }

    /// The ones that leave the list when they're removed. One that a watched folder also shows would stay.
    public func removable(of projects: [Project]) -> [Project] {
        projects.filter { canRemove($0) && parentFolder(of: $0) == nil }
    }

    /// Takes a project off the list. Its folder isn't touched.
    public func remove(_ project: Project) {
        remove([project])
    }

    public func remove(_ projects: [Project]) {
        guard !added.isDisjoint(with: projects) else { return }
        added.subtract(projects)
        save()
        updateProjects()
    }

    /// Whether it's a folder, and not a file or something that only looks like one in Finder, like an app.
    public nonisolated static func canAdd(_ url: URL) -> Bool {
        FolderSearch.path(of: url) != nil && (try? url.resourceValues(forKeys: [.isPackageKey]))?.isPackage != true
    }

    /// Works out what each picked folder is and adds it: a project by itself, or every folder that holds Git projects.
    public func addWhatever(isIn folders: [URL]) async -> AddResult {
        var looks: [(path: String, result: FolderSearch.Result)] = []
        for path in Set(folders.compactMap(FolderSearch.path(of:))).sorted() {
            looks.append((path, await FolderSearch.look(at: path)))
        }

        let listed = Set(projects)
        var result = AddResult()
        var picked: Set<Project> = [], withoutGit: Set<Project> = []
        for (path, look) in looks {
            let folder = Project(path: path), found = look.holders.values.reduce(into: Set()) { $0.formUnion($1) }
            if look.isProject {
                picked.insert(folder)
                if !look.usesGit { withoutGit.insert(folder) }
                let parent = ParentFolder(path: path)
                if !parentFolders.contains(parent), let inside = look.holders[parent], !inside.isSubset(of: listed) {
                    result.inside[parent] = inside.subtracting(listed)
                }
            } else if !look.couldRead {
                result.unreadable.insert(folder)
            } else {
                picked.formUnion(found)
                result.watched.formUnion(look.holders.keys)
                if look.stoppedEarly { result.tooBig.insert(ParentFolder(path: path)) }
                if look.leftOutPersonalFolders { result.leftOutPersonalFolders = true }
                if parentFolders.contains(ParentFolder(path: path)) {
                    result.watched.insert(ParentFolder(path: path))
                } else if listed.contains(folder) {
                    picked.insert(folder)
                } else if found.isEmpty, !look.stoppedEarly, !look.leftOutPersonalFolders {
                    result.empty.insert(folder)
                }
            }
        }
        // Picked along with a project it's in, or with the folder that holds it.
        result.inside = result.inside.mapValues { $0.subtracting(picked) }.filter { !$0.value.isEmpty }
        result.added = picked.subtracting(listed)
        result.alreadyListed = picked.intersection(listed)

        // One that a watched folder shows leaves with that folder, so it isn't added by itself too.
        let watched = Set(parentFolders).union(result.watched)
        added.formUnion(result.added.filter { withoutGit.contains($0) || !watched.contains(Self.parent(of: $0)) })
        parentFolders = Self.sorted(watched)
        save()
        updateProjects()
        await refresh()
        return result
    }

    /// Adds a folder whose Git projects are all shown, including ones created later.
    public func addParentFolder(_ folder: URL) async {
        guard let path = FolderSearch.path(of: folder) else { return }
        let parent = ParentFolder(path: path)
        if !parentFolders.contains(parent) {
            parentFolders = Self.sorted(Set(parentFolders).union([parent]))
            save()
        }
        await refresh()
    }

    /// Takes a parent folder and the projects found in it off the list. The folder isn't touched.
    public func removeParentFolder(_ parent: ParentFolder) async {
        guard parentFolders.contains(parent) else { return }
        parentFolders.removeAll { $0 == parent }
        save()
        await refresh()
    }

    /// Searches the parent folders again, for projects that were created, moved, or deleted.
    public func refresh() async {
        let parents = parentFolders
        let result = await FolderSearch.projects(in: parents)
        // The parent folders changed during the search, so a newer search has the right answer.
        guard parents == parentFolders else { return }
        if found != result {
            found = result
            defaults.set(Self.sorted(found).map(\.path), forKey: Self.foundKey)
        }
        updateProjects()
        if searched != Set(parents) { searched = Set(parents) }
    }

    private func updateProjects() {
        let updated = Self.sorted(added.union(found))
        if updated != projects { projects = updated }
    }

    private func save() {
        defaults.set(Self.sorted(added).map(\.path), forKey: Self.projectsKey)
        defaults.set(parentFolders.map(\.path), forKey: Self.parentFoldersKey)
    }

    private static func sorted<Item: Folder>(_ items: Set<Item>) -> [Item] {
        items.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.path < $1.path : order == .orderedAscending
        }
    }
}
