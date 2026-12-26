/// The projects picked in the window's list. It goes by their paths, so it stays the same wherever they move in the list.
public struct ProjectSelection: Equatable, Sendable {
    private var picked: Set<Project.ID> = []
    /// The project that was last picked alone, which is the one to go back to after picking several.
    private var last: Project.ID?

    public init() {}

    public var isEmpty: Bool { picked.isEmpty }

    /// Picks exactly these. The list says there are none after a click on its empty part, or when the only one is
    /// Command-clicked. One stays then, because the window always shows something.
    public mutating func pick(_ ids: Set<Project.ID>, in list: [Project]) {
        guard !ids.isEmpty else { return keepOne(in: list) }
        picked = ids
        if ids.count == 1 { last = ids.first }
    }

    /// Goes back to one of them: the one that was open before the others joined it, or else the first in the list.
    public mutating func keepOne(in list: [Project]) {
        guard picked.count > 1 else { return }
        let picked = list.map(\.id).filter(picked.contains)
        guard let one = picked.first(where: { $0 == last }) ?? picked.first else { return }
        self.picked = [one]
        last = one
    }

    /// The picked projects that still exist. A search leaves out the ones it hides, so nothing happens to a project that's
    /// out of sight, and they're back when it ends. One project alone stays open while a search hides it.
    public func projects(in all: [Project], shown: [Project]) -> [Project] {
        let existing = all.filter { picked.contains($0.id) }
        guard existing.count > 1 else { return existing }
        let visible = shown.filter { picked.contains($0.id) }
        return visible.isEmpty ? [existing.first { $0.id == last } ?? existing[0]] : visible
    }
}
