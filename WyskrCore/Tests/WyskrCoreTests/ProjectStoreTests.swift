import Foundation
import Testing
@testable import WyskrCore

/// Each test gets its own folder and its own saved settings, so none of them touch the real list.
@MainActor
final class ProjectStoreTests {
    private let suite = "wyskr-tests-\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: suite, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        // A full path keeps the settings file in the test's folder. A plain name would leave one behind in ~/Library/Preferences.
        defaults = try #require(UserDefaults(suiteName: root.appending(path: "settings").path))
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeFolder(_ path: String) throws -> URL {
        let folder = root.appending(path: path, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func startsEmpty() {
        #expect(ProjectStore(defaults: defaults).projects.isEmpty)
    }

    @Test func remembersProjectsNextTime() throws {
        let store = ProjectStore(defaults: defaults)
        store.add([try makeFolder("alpha"), try makeFolder("beta")])

        let reopened = ProjectStore(defaults: defaults)
        #expect(reopened.projects.map(\.name) == ["alpha", "beta"])
        #expect(reopened.projects == store.projects)
    }

    @Test func keepsProjectsAddedEarlier() throws {
        ProjectStore(defaults: defaults).add([try makeFolder("alpha")])
        ProjectStore(defaults: defaults).add([try makeFolder("beta")])

        #expect(ProjectStore(defaults: defaults).projects.map(\.name) == ["alpha", "beta"])
    }

    @Test func sortsTheWayFinderDoes() throws {
        let store = ProjectStore(defaults: defaults)
        store.add([try makeFolder("site 10"), try makeFolder("Zebra"), try makeFolder("site 2"), try makeFolder("apple")])

        #expect(store.projects.map(\.name) == ["apple", "site 2", "site 10", "Zebra"])
    }

    @Test func addsAFolderOnce() throws {
        let folder = try makeFolder("alpha")
        let link = root.appending(path: "link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder)

        let store = ProjectStore(defaults: defaults)
        store.add([folder, folder, link, root.appending(path: "beta/../alpha")])
        store.add([folder])

        #expect(store.projects.map(\.name) == ["alpha"])
    }

    @Test func treatsCapitalLettersAsTheDiskDoes() throws {
        let folder = try makeFolder("alpha")
        let shouted = root.appending(path: "ALPHA")
        // On a disk that tells capitals apart, ALPHA doesn't exist, so it's skipped either way.
        let store = ProjectStore(defaults: defaults)
        store.add([shouted, folder])

        #expect(store.projects.map(\.name) == ["alpha"])
    }

    @Test func keepsFoldersWithTheSameNameApart() throws {
        let store = ProjectStore(defaults: defaults)
        store.add([try makeFolder("one/app"), try makeFolder("two/app")])

        #expect(store.projects.map(\.name) == ["app", "app"])
        #expect(Set(store.projects.map(\.id)).count == 2)
    }

    @Test func skipsFilesAndMissingFolders() throws {
        let file = root.appending(path: "notes.txt")
        try Data().write(to: file)

        let store = ProjectStore(defaults: defaults)
        store.add([file, root.appending(path: "missing"), try #require(URL(string: "https://example.com"))])

        #expect(store.projects.isEmpty)
        #expect(defaults.object(forKey: ProjectStore.projectsKey) == nil)
    }

    @Test func keepsAProjectWhoseFolderIsGone() throws {
        let folder = try makeFolder("alpha")
        ProjectStore(defaults: defaults).add([folder])
        try FileManager.default.removeItem(at: folder)

        #expect(ProjectStore(defaults: defaults).projects.map(\.name) == ["alpha"])
    }

    @Test func leavesTheProjectFolderAlone() throws {
        let folder = try makeFolder("alpha")
        try Data("hello".utf8).write(to: folder.appending(path: "file.txt"))
        let before = try FileManager.default.attributesOfItem(atPath: folder.path)[.modificationDate] as? Date

        ProjectStore(defaults: defaults).add([folder])

        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["file.txt"])
        #expect(try FileManager.default.attributesOfItem(atPath: folder.path)[.modificationDate] as? Date == before)
    }

    @Test func removesAProjectForGood() throws {
        let folder = try makeFolder("alpha")
        let store = ProjectStore(defaults: defaults)
        store.add([folder, try makeFolder("beta")])
        store.remove(try #require(store.projects.first))

        #expect(store.projects.map(\.name) == ["beta"])
        #expect(ProjectStore(defaults: defaults).projects.map(\.name) == ["beta"])
        #expect(FileManager.default.fileExists(atPath: folder.path))
    }

    // MARK: Parent folders

    @Test func findsOnlyGitProjectsDirectlyInside() async throws {
        let parent = try makeFolder("parent")
        _ = try makeFolder("parent/normal/.git")
        _ = try makeFolder("parent/not-a-project")
        _ = try makeFolder("parent/group/nested/.git")
        _ = try makeFolder("parent/.hidden/.git")
        try Data("gitdir: elsewhere".utf8).write(to: makeFolder("parent/worktree").appending(path: ".git"))
        try Data().write(to: parent.appending(path: "notes.txt"))

        let store = ProjectStore(defaults: defaults)
        await store.addParentFolder(parent)

        #expect(store.projects.map(\.name) == ["normal", "worktree"])
    }

    @Test func remembersParentFolders() async throws {
        let parent = try makeFolder("parent")
        _ = try makeFolder("parent/alpha/.git")
        await ProjectStore(defaults: defaults).addParentFolder(parent)

        let reopened = ProjectStore(defaults: defaults)
        #expect(!reopened.hasSearched)
        // The names it found last time show before the search is done.
        #expect(reopened.projects.map(\.name) == ["alpha"])
        await reopened.refresh()

        #expect(reopened.hasSearched)
        #expect(reopened.parentFolders.map(\.name) == ["parent"])
        #expect(reopened.projects.map(\.name) == ["alpha"])
    }

    @Test func forgetsWhatWasFoundInAFolderThatIsNoLongerListed() async throws {
        let parent = try makeFolder("parent")
        _ = try makeFolder("parent/alpha/.git")
        await ProjectStore(defaults: defaults).addParentFolder(parent)
        defaults.removeObject(forKey: ProjectStore.parentFoldersKey)

        let reopened = ProjectStore(defaults: defaults)
        #expect(reopened.projects.isEmpty)
        #expect(reopened.hasSearched)
    }

    @Test func noticesNewAndDeletedProjects() async throws {
        let parent = try makeFolder("parent")
        _ = try makeFolder("parent/alpha/.git")
        let store = ProjectStore(defaults: defaults)
        await store.addParentFolder(parent)

        _ = try makeFolder("parent/beta/.git")
        try FileManager.default.removeItem(at: parent.appending(path: "alpha"))
        await store.refresh()

        #expect(store.projects.map(\.name) == ["beta"])
    }

    @Test func showsAProjectOnceWhenAddedBothWays() async throws {
        let parent = try makeFolder("parent")
        _ = try makeFolder("parent/alpha/.git")
        let store = ProjectStore(defaults: defaults)
        store.add([parent.appending(path: "alpha")])
        await store.addParentFolder(parent)
        await store.addParentFolder(parent)

        #expect(store.projects.map(\.name) == ["alpha"])
        #expect(store.parentFolders.count == 1)
    }

    @Test func removingAParentFolderKeepsProjectsAddedByThemselves() async throws {
        let parent = try makeFolder("parent")
        _ = try makeFolder("parent/alpha/.git")
        _ = try makeFolder("parent/beta/.git")
        let store = ProjectStore(defaults: defaults)
        store.add([parent.appending(path: "alpha")])
        await store.addParentFolder(parent)
        #expect(store.projects.map(store.canRemove) == [true, false])

        await store.removeParentFolder(try #require(store.parentFolders.first))

        #expect(store.projects.map(\.name) == ["alpha"])
        #expect(ProjectStore(defaults: defaults).parentFolders.isEmpty)
        #expect(FileManager.default.fileExists(atPath: parent.appending(path: "beta").path))
    }

    @Test func knowsWhichProjectsLeaveWithAParentFolder() async throws {
        let parent = try makeFolder("parent")
        let kept = try makeFolder("parent/kept")
        _ = try makeFolder("parent/kept/.git")
        _ = try makeFolder("parent/found/.git")
        let store = ProjectStore(defaults: defaults)
        store.add([kept, try makeFolder("elsewhere")])
        await store.addParentFolder(parent)

        let folder = try #require(store.parentFolders.first)
        #expect(store.projects.map { store.parentFolder(of: $0) } == [nil, folder, folder])
        #expect(store.projectsLeaving(with: folder).map(\.name) == ["found"])
    }

    @Test func removesParentFoldersAtTheSameTime() async throws {
        let one = try makeFolder("one"), two = try makeFolder("two")
        _ = try makeFolder("one/alpha/.git")
        _ = try makeFolder("two/beta/.git")
        let store = ProjectStore(defaults: defaults)
        await store.addParentFolder(one)
        await store.addParentFolder(two)
        #expect(store.projects.count == 2)

        let parents = store.parentFolders
        async let first: Void = store.removeParentFolder(parents[0])
        async let second: Void = store.removeParentFolder(parents[1])
        _ = await (first, second)

        #expect(store.projects.isEmpty)
        #expect(ProjectStore(defaults: defaults).parentFolders.isEmpty)
    }

    @Test func bringsProjectsBackWhenADriveReturns() async throws {
        let parent = try makeFolder("parent")
        let away = root.appending(path: "away")
        _ = try makeFolder("parent/alpha/.git")
        let store = ProjectStore(defaults: defaults)
        await store.addParentFolder(parent)

        try FileManager.default.moveItem(at: parent, to: away)
        await store.refresh()
        #expect(store.projects.isEmpty)
        #expect(store.parentFolders.count == 1)

        try FileManager.default.moveItem(at: away, to: parent)
        await store.refresh()
        #expect(store.projects.map(\.name) == ["alpha"])
    }
}
