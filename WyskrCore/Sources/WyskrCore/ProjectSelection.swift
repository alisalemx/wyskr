/// The projects picked in the window's list. It goes by their paths, so it stays the same wherever they move in the list.
public struct ProjectSelection: Equatable, Sendable {
    private var picked: Set<Project.ID> = []
    /// The one whose details are open. It stays open while others join it.
    private var open: Project.ID?

    public init() {}

    public var isEmpty: Bool { picked.isEmpty }

    /// Picks exactly these. `current` is the project on screen, which stays open when it's one of them, and otherwise the
    /// first of them in the list opens. The list says there are none after a click on its empty part, or when the only one
    /// is Command-clicked. The one on screen stays then, because the window always shows something.
    public mutating func pick(_ ids: Set<Project.ID>, current: Project?, in list: [Project]) {
        guard !ids.isEmpty else { return keep(current) }
        picked = ids
        open = current.map(\.id).flatMap { ids.contains($0) ? $0 : nil } ?? list.first { ids.contains($0.id) }?.id
    }

    /// Goes back to only the project on screen.
    public mutating func keep(_ current: Project?) {
        guard let current else { return }
        picked = [current.id]
        open = current.id
    }

    /// Remembers which picked project is on screen, so it stays there when the projects move in the list.
    public mutating func opened(_ current: Project?) {
        if let current, picked.contains(current.id) { open = current.id }
    }

    /// The project to show details of: the open one, or the first picked one in the list when that's gone.
    public func openProject(in all: [Project], list: [Project]) -> Project? {
        let existing = all.filter { picked.contains($0.id) }
        return existing.first { $0.id == open } ?? list.first { picked.contains($0.id) } ?? existing.first
    }

    /// The picked projects in the list. A search leaves out the ones it hides, so nothing happens to a project that's out of
    /// sight, and they're back when it ends.
    public func projects(in list: [Project]) -> [Project] {
        list.filter { picked.contains($0.id) }
    }
}
