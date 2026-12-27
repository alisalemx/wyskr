import Foundation

/// A heading in the list of projects, in the order they're shown. Each way of grouping uses some of them.
public enum ProjectGroup: Hashable, Sendable {
    /// A server closed by itself, and nothing else is running. It goes first in every grouping, because it needs attention.
    case closed
    case running
    /// Pinned. By what's running, only while nothing is.
    case pinned
    case idle

    case changes, pushOrPull, noRemoteBranch
    /// Nothing to do that Wyskr knows of, but it can't say that the project is synced.
    case unsure
    case synced
    case notGit
    /// Git hasn't been read yet.
    case reading

    /// Found in this watched folder.
    case folder(ParentFolder)
    /// Added by itself, and in none of the watched folders.
    case unwatched

    /// The group for a project's Git status. Its first mark decides, so changes to commit come before what there is to push.
    init(_ state: GitState?, now: Date) {
        self = switch state {
        case nil: .reading
        case .notGit?: .notGit
        case let state?:
            switch state.marks(now: now).first {
            case .changes: .changes
            case .ahead, .behind, .aheadAndBehind: .pushOrPull
            case .noRemoteBranch: .noRemoteBranch
            case .synced: .synced
            case .oldFetch, .unknown, nil: .unsure
            }
        }
    }
}

/// Where every project goes in the list.
public struct ProjectArrangement: Equatable, Sendable {
    struct Place: Equatable, Sendable {
        let group: ProjectGroup
        /// Ahead of the others under the same heading, because something is running.
        let isFirst: Bool
        let isPinned: Bool
        /// The watched folder it was found in, when the projects are grouped by folder.
        var folder: ParentFolder?
    }

    public let grouping: ProjectGrouping
    /// Whether enough is known to put the projects under their headings.
    public let isSettled: Bool
    var places: [Project.ID: Place]
    /// The watched folders in the order of their headings.
    var folders: [ParentFolder] = []

    public init() {
        self.init(grouping: .activity, isSettled: false, places: [:])
    }

    init(grouping: ProjectGrouping, isSettled: Bool, places: [Project.ID: Place]) {
        self.grouping = grouping
        self.isSettled = isSettled
        self.places = places
    }

    public func group(of project: Project) -> ProjectGroup? {
        places[project.id]?.group
    }

    /// The projects in their groups, without the groups that have none.
    public func groups(of projects: [Project]) -> [(kind: ProjectGroup, projects: [Project])] {
        let unknown: ProjectGroup = switch grouping {
        case .activity: .idle
        case .gitStatus: .reading
        case .folder: .unwatched
        }
        let groups = Dictionary(grouping: projects) { places[$0.id]?.group ?? unknown }
        let order: [ProjectGroup] = [.closed, .running, .pinned, .idle, .changes, .pushOrPull, .noRemoteBranch, .unsure, .synced, .notGit, .reading]
            + folders.map(ProjectGroup.folder) + [.unwatched]
        return order.compactMap { kind in
            groups[kind].map { projects in
                let isFirst = { (project: Project) in places[project.id]?.isFirst ?? false }
                return (kind, projects.filter(isFirst) + projects.filter { !isFirst($0) })
            }
        }
    }

    /// The same projects where `earlier` had them, so none moves while someone is about to click it.
    /// One that was only just read goes to its own place, and so does one the person just pinned or unpinned,
    /// or whose watched folder was just added or removed.
    public func holding(_ earlier: ProjectArrangement) -> ProjectArrangement {
        guard grouping != .activity, earlier.grouping == grouping else { return self }
        var held = self
        for (id, place) in places {
            guard let old = earlier.places[id], old.group != .reading, old.isPinned == place.isPinned, old.folder == place.folder else { continue }
            held.places[id] = old
        }
        return held
    }
}

extension ServerRunner {
    /// By Git status, everything waits under one heading until `isReady`, so nothing moves from heading to heading while it loads.
    public func arrangement(
        of projects: [Project], by grouping: ProjectGrouping, isReady: Bool, now: Date = .now, state: (Project) -> GitState?
    ) -> ProjectArrangement {
        let isSettled = grouping != .gitStatus || isReady
        let places = projects.map { project in
            let activity = group(of: project), isPinned = monitor.store.isPinned(project)
            let place = switch grouping {
            case .activity:
                ProjectArrangement.Place(group: activity, isFirst: false, isPinned: isPinned)
            case .gitStatus:
                ProjectArrangement.Place(
                    group: !isSettled ? .reading : activity == .closed ? .closed : isPinned ? .pinned : ProjectGroup(state(project), now: now),
                    isFirst: isSettled && activity == .running, isPinned: isPinned)
            case .folder:
                folderPlace(of: project, activity: activity, isPinned: isPinned)
            }
            return (project.id, place)
        }
        var arrangement = ProjectArrangement(grouping: grouping, isSettled: isSettled, places: Dictionary(places) { first, _ in first })
        if grouping == .folder { arrangement.folders = monitor.store.parentFoldersByTitle }
        return arrangement
    }

    private func folderPlace(of project: Project, activity: ProjectGroup, isPinned: Bool) -> ProjectArrangement.Place {
        let folder = monitor.store.parentFolder(of: project)
        return ProjectArrangement.Place(
            group: activity == .closed ? .closed : isPinned ? .pinned : folder.map(ProjectGroup.folder) ?? .unwatched,
            isFirst: activity == .running, isPinned: isPinned, folder: folder)
    }
}
