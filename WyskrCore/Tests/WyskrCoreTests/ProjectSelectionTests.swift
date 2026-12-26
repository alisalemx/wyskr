import Testing
@testable import WyskrCore

struct ProjectSelectionTests {
    private let list = ["a", "b", "c", "d"].map { Project(path: "/" + $0) }
    private var selection = ProjectSelection()

    private func names(shown: [Project]? = nil, all: [Project]? = nil) -> String {
        selection.projects(in: all ?? list, shown: shown ?? all ?? list).map(\.name).joined()
    }

    @Test mutating func goesBackToTheOneThatWasOpen() {
        selection.pick(["/c"], in: list)
        selection.pick(["/a", "/b", "/c"], in: list)
        #expect(names() == "abc")
        selection.keepOne(in: list)
        #expect(names() == "c")
    }

    @Test mutating func goesBackToTheFirstInTheListWhenThatOneIsGone() {
        selection.pick(["/a"], in: list)
        selection.pick(["/b", "/d"], in: list)
        // As the list has them, not by name.
        selection.pick([], in: list.reversed())
        #expect(names() == "d")
    }

    @Test mutating func alwaysKeepsOne() {
        selection.pick(["/b"], in: list)
        selection.pick([], in: list)
        #expect(names() == "b")
    }

    @Test mutating func leavesOutWhatASearchHides() {
        selection.pick(["/b"], in: list)
        #expect(names(shown: [list[0]]) == "b")
        selection.pick(["/a", "/b", "/c"], in: list)
        #expect(names(shown: Array(list[..<2])) == "ab")
        #expect(names(shown: [list[3]]) == "b")
        #expect(names() == "abc")
    }

    @Test mutating func survivesMovesAndProjectsThatLeave() {
        selection.pick(["/a", "/b", "/c"], in: list)
        #expect(names(all: list.reversed()) == "cba")
        #expect(names(all: Array(list[1...])) == "bc")
        #expect(names(all: [list[2], list[3]]) == "c")
        #expect(names(all: [list[3]]) == "")
    }
}
