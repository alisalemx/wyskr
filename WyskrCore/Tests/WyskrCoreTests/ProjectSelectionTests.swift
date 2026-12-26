import Testing
@testable import WyskrCore

struct ProjectSelectionTests {
    private let list = ["a", "b", "c", "d"].map { Project(path: "/" + $0) }
    private var selection = ProjectSelection()

    /// Picks these in the list, the way the window does.
    private mutating func pick(_ names: String, in list: [Project]? = nil) {
        let list = list ?? self.list
        selection.pick(Set(names.map { "/\($0)" }), current: selection.openProject(in: self.list, list: list), in: list)
    }

    private func names(in list: [Project]? = nil) -> String {
        selection.projects(in: list ?? self.list).map(\.name).joined()
    }

    private func open(in all: [Project]? = nil, list: [Project]? = nil) -> String? {
        selection.openProject(in: all ?? self.list, list: list ?? all ?? self.list)?.name
    }

    @Test mutating func keepsTheOpenProjectWhileOthersJoinIt() {
        pick("c")
        pick("abc")
        #expect(names() == "abc")
        #expect(open() == "c")
        selection.keep(selection.openProject(in: list, list: list))
        #expect(names() == "c")
        #expect(open() == "c")
    }

    @Test mutating func opensTheFirstInTheListWhenTheOpenOneIsLeftOut() {
        pick("a")
        pick("ab")
        // As the list has them, not by name.
        pick("bd", in: list.reversed())
        #expect(open() == "d")
        // It stays on that one when the projects move.
        #expect(open(list: list) == "d")
    }

    @Test mutating func alwaysKeepsOne() {
        pick("b")
        pick("")
        #expect(names() == "b")
        pick("ab")
        pick("")
        #expect(names() == "b")
    }

    @Test mutating func leavesOutWhatASearchHides() {
        pick("c")
        pick("abc")
        #expect(names(in: Array(list[..<2])) == "ab")
        #expect(open(list: Array(list[..<2])) == "c")
        #expect(names() == "abc")
    }

    @Test mutating func survivesMovesAndProjectsThatLeave() {
        pick("a")
        pick("abc")
        #expect(names(in: list.reversed()) == "cba")
        #expect(open(list: list.reversed()) == "a")

        let left = Array(list[1...])
        #expect(open(in: left) == "b")
        selection.opened(selection.openProject(in: left, list: left))
        #expect(open(in: left, list: left.reversed()) == "b")
        #expect(open(in: [list[3]]) == nil)
    }
}
