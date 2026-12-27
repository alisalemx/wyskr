import Foundation
import Testing
@testable import WyskrCore

struct ProjectArrangementTests {
    private let now = Date.now
    private let projects = ["alpha", "beta", "gamma"].map { Project(path: "/made-up/\($0)") }

    private func arrange(_ groups: [ProjectGroup], pinned: Set<Int> = [], by grouping: ProjectGrouping = .gitStatus) -> ProjectArrangement {
        let places = zip(projects, groups).enumerated().map { index, item in
            (item.0.id, ProjectArrangement.Place(group: item.1, isFirst: false, isPinned: pinned.contains(index)))
        }
        return ProjectArrangement(grouping: grouping, isSettled: true, places: Dictionary(uniqueKeysWithValues: places))
    }

    private func groups(_ arrangement: ProjectArrangement) -> [ProjectGroup?] { projects.map(arrangement.group) }

    @Test func everyStatusHasItsHeading() {
        func group(changes: Int = 0, _ remote: GitStatus.Remote, fetched hours: Double? = 1) -> ProjectGroup {
            var status = GitStatus()
            status.changes = changes
            status.remote = remote
            status.lastFetch = hours.map { now.addingTimeInterval(-$0 * 3600) }
            return ProjectGroup(.status(status), now: now)
        }
        func compared(_ ahead: Int, _ behind: Int) -> GitStatus.Remote { .compared(upstream: "origin/main", ahead: ahead, behind: behind) }

        #expect(group(compared(0, 0)) == .synced)
        #expect(group(compared(0, 0), fetched: 25) == .unsure)
        #expect(group(compared(0, 0), fetched: nil) == .unsure)
        #expect(group(compared(1, 0)) == .pushOrPull)
        #expect(group(compared(0, 1)) == .pushOrPull)
        #expect(group(compared(1, 1)) == .pushOrPull)
        #expect(group(changes: 1, compared(1, 1)) == .changes)
        #expect(group(.none) == .noRemoteBranch)
        #expect(group(.missing(upstream: "origin/main")) == .unsure)
        #expect(ProjectGroup(.notGit, now: now) == .notGit)
        #expect(ProjectGroup(.folderMissing, now: now) == .unsure)
        #expect(ProjectGroup(nil, now: now) == .reading)
    }

    @Test func nothingMovesWhileHeld() {
        let before = arrange([.synced, .synced, .changes])
        let after = arrange([.pushOrPull, .synced, .synced])
        #expect(groups(after.holding(before)) == [.synced, .synced, .changes])
    }

    @Test func aProjectReadWhileHeldGoesToItsPlaceAndStays() {
        let reading = arrange([.synced, .reading, .synced])
        let read = arrange([.synced, .synced, .synced]).holding(reading)
        #expect(groups(read) == [.synced, .synced, .synced])
        #expect(groups(arrange([.synced, .pushOrPull, .synced]).holding(read)) == [.synced, .synced, .synced])
    }

    @Test func pinningMovesAProjectWhileHeld() {
        let before = arrange([.synced, .synced, .synced])
        #expect(groups(arrange([.pinned, .changes, .synced], pinned: [0]).holding(before)) == [.pinned, .synced, .synced])
    }

    @Test func aProjectLeavesItsFolderWhileHeldWhenTheFolderIsRemoved() {
        let work = ParentFolder(path: "/made-up")
        func arrange(_ folder: ParentFolder?, runningFirst: Bool) -> ProjectArrangement {
            let place = ProjectArrangement.Place(group: folder.map(ProjectGroup.folder) ?? .unwatched, isFirst: runningFirst, isPinned: false, folder: folder)
            return ProjectArrangement(grouping: .folder, isSettled: true, places: [projects[1].id: place])
        }
        let before = arrange(work, runningFirst: false)
        #expect(arrange(work, runningFirst: true).holding(before) == before)
        #expect(arrange(nil, runningFirst: false).holding(before).group(of: projects[1]) == .unwatched)
    }

    @Test func groupsByWhatIsRunningNeverHold() {
        let before = arrange([.idle, .idle, .idle], by: .activity)
        #expect(groups(arrange([.running, .idle, .idle], by: .activity).holding(before)) == [.running, .idle, .idle])
        // Changing the setting shows right away too.
        #expect(groups(arrange([.synced, .synced, .synced]).holding(before)) == [.synced, .synced, .synced])
    }
}
