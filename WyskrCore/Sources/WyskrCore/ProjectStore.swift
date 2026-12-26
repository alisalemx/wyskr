import Foundation
import Observation

/// The one list of projects. The panel, the window, and every feature read it from here.
///
/// A project gets in by itself, or because it's a Git project directly inside a parent folder.
@MainActor
@Observable
public final class ProjectStore {
    static let projectsKey = "projects"
    static let parentFoldersKey = "parentFolders"
    static let foundKey = "foundProjects"

    /// Sorted by name, the way Finder sorts.
    public private(set) var projects: [Project]
    public private(set) var parentFolders: [ParentFolder]
    /// False until every parent folder has been searched once, so nobody sees "No projects" too early.
    public var hasSearched: Bool { searched.isSuperset(of: parentFolders) }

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

    private static func parent(of project: Project) -> ParentFolder {
        ParentFolder(path: (project.path as NSString).deletingLastPathComponent)
    }

    /// The projects that leave the list with the folder, which leaves out any that were also added by themselves.
    public func projectsLeaving(with parent: ParentFolder) -> [Project] {
        projects.filter { !added.contains($0) && parentFolder(of: $0) == parent }
    }

    /// Takes a project off the list. Its folder isn't touched.
    public func remove(_ project: Project) {
        guard added.remove(project) != nil else { return }
        save()
        updateProjects()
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
