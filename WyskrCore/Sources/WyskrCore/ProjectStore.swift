import Foundation
import Observation

/// The one list of projects. The panel, the window, and every feature read it from here.
@MainActor
@Observable
public final class ProjectStore {
    static let key = "projects"

    /// Sorted by name, the way Finder sorts.
    public private(set) var projects: [Project]

    @ObservationIgnored private let defaults: UserDefaults

    /// Keeps a project whose folder is missing, because it may be on a drive that isn't connected.
    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let paths = defaults.stringArray(forKey: Self.key) ?? []
        projects = Self.sorted(Set(paths.map(Project.init(path:))))
    }

    /// Adds the folders that exist and aren't in the list yet, and saves the list. Anything else is skipped.
    public func add(_ folders: [URL]) {
        let updated = Set(projects).union(folders.compactMap(Self.project(at:)))
        guard updated.count > projects.count else { return }
        projects = Self.sorted(updated)
        defaults.set(projects.map(\.path), forKey: Self.key)
    }

    /// Uses the path as it is on disk, so a link or different capital letters can't add a folder twice.
    private static func project(at url: URL) -> Project? {
        guard url.isFileURL,
              let values = try? url.resolvingSymlinksInPath()
                  .resourceValues(forKeys: [.isDirectoryKey, .canonicalPathKey]),
              values.isDirectory == true,
              let path = values.canonicalPath
        else { return nil }
        return Project(path: path)
    }

    private static func sorted(_ projects: Set<Project>) -> [Project] {
        projects.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.path < $1.path : order == .orderedAscending
        }
    }
}
