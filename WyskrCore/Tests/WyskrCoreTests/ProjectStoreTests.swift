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

    @Test func remembersPinsNextTimeWithoutTouchingTheProject() throws {
        let store = ProjectStore(defaults: defaults)
        store.add([try makeFolder("alpha"), try makeFolder("beta")])
        let alpha = store.projects[0], beta = store.projects[1]
        store.setPinned(true, for: alpha)
        store.setPinned(true, for: beta)
        store.setPinned(false, for: alpha)

        let reopened = ProjectStore(defaults: defaults)
        #expect(!reopened.isPinned(alpha))
        #expect(reopened.isPinned(beta))
        #expect(try FileManager.default.contentsOfDirectory(atPath: beta.path).isEmpty)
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

    @Test func pinsAndRemovesSeveralAtOnce() async throws {
        let parent = try makeFolder("work"), found = try makeFolder("work/found/.git").deletingLastPathComponent()
        let store = ProjectStore(defaults: defaults)
        store.add([try makeFolder("alpha"), try makeFolder("beta"), try makeFolder("gamma"), found])
        await store.addParentFolder(parent)
        let some = store.projects.filter { $0.name != "gamma" }
        #expect(some.map(\.name) == ["alpha", "beta", "found"])

        store.setPinned(true, for: some)
        #expect(ProjectStore(defaults: defaults).projects.filter(store.isPinned) == some)
        store.setPinned(false, for: Array(some.prefix(2)))
        #expect(store.projects.filter(store.isPinned).map(\.name) == ["found"])

        // The watched folder still shows this one, so it isn't counted as leaving.
        let removable = store.removable(of: some)
        #expect(removable.map(\.name) == ["alpha", "beta"])
        store.remove(removable)
        #expect(store.projects.map(\.name) == ["found", "gamma"])
        #expect(ProjectStore(defaults: defaults).projects.map(\.name) == ["found", "gamma"])
        #expect(removable.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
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

    // MARK: Adding whatever is picked

    private func makeProject(_ path: String) throws -> URL {
        _ = try makeFolder(path + "/.git")
        return try makeFolder(path)
    }

    private func makePackage(_ path: String) throws -> URL {
        let folder = try makeFolder(path)
        try Data("{}".utf8).write(to: folder.appending(path: "package.json"))
        return folder
    }

    @Test func addsAPickedProjectByItself() async throws {
        let store = ProjectStore(defaults: defaults)
        let result = await store.addWhatever(isIn: [try makeProject("site"), try makePackage("no-git")])

        #expect(store.projects.map(\.name) == ["no-git", "site"])
        #expect(store.projects.allSatisfy(store.canRemove))
        #expect(store.parentFolders.isEmpty)
        #expect(result.speaksForItself)
    }

    @Test func addsAndWatchesAFolderOfProjects() async throws {
        _ = try makeProject("work/alpha")
        _ = try makeProject("work/beta")
        _ = try makePackage("work/no-git")
        let store = ProjectStore(defaults: defaults)
        let result = await store.addWhatever(isIn: [try makeFolder("work")])

        #expect(store.projects.map(\.name) == ["alpha", "beta"])
        #expect(!store.projects.contains(where: store.canRemove))
        #expect(result.title == "Added 2 projects")
        #expect(result.details.count == 1)
        #expect(!result.speaksForItself)

        _ = try makeProject("work/later")
        await store.refresh()
        #expect(store.projects.count == 3)
    }

    @Test func findsProjectsInGroupsButNotInsideProjects() async throws {
        _ = try makeProject("dev/top")
        _ = try makeProject("dev/top/copy")
        _ = try makeProject("dev/clients/one/site")
        _ = try makeProject("dev/clients/one/two/too-deep")
        _ = try makePackage("dev/plain")
        _ = try makeProject("dev/plain/inside")
        _ = try makeProject("dev/node_modules/dependency")
        _ = try makeProject("dev/Tool.app/bundled")
        let store = ProjectStore(defaults: defaults)
        _ = await store.addWhatever(isIn: [try makeFolder("dev")])

        #expect(store.projects.map(\.name) == ["site", "top"])
        #expect(store.parentFolders.map(\.name) == ["dev", "one"])
    }

    @Test func neverFollowsALinkInside() async throws {
        let outside = try makeProject("outside/secret")
        let picked = try makeFolder("picked")
        _ = try makeProject("picked/real")
        let files = FileManager.default
        try files.createSymbolicLink(at: picked.appending(path: "link"), withDestinationURL: outside)
        try files.createSymbolicLink(at: picked.appending(path: "group"), withDestinationURL: root.appending(path: "outside"))
        let store = ProjectStore(defaults: defaults)
        _ = await store.addWhatever(isIn: [picked])
        await store.refresh()

        #expect(store.projects.map(\.name) == ["real"])
        #expect(store.parentFolders.map(\.name) == ["picked"])
    }

    @Test func offersTheProjectsInsideAProject() async throws {
        let outer = try makeProject("outer")
        _ = try makeProject("outer/own")
        try Data("gitdir: elsewhere".utf8).write(to: makeFolder("outer/submodule").appending(path: ".git"))
        let store = ProjectStore(defaults: defaults)
        let result = await store.addWhatever(isIn: [outer])

        #expect(store.projects.map(\.name) == ["outer"])
        guard case .projectsInside(let folders, 2)? = result.offer else { Issue.record("No offer"); return }
        for folder in folders { await store.addParentFolder(folder.folder) }
        #expect(store.projects.map(\.name) == ["outer", "own", "submodule"])
        #expect(await store.addWhatever(isIn: [outer]).offer == nil)
    }

    @Test func leavesSubmodulesToTheirProject() async throws {
        let outer = try makeProject("outer")
        try Data("gitdir: elsewhere".utf8).write(to: makeFolder("outer/submodule").appending(path: ".git"))
        let result = await ProjectStore(defaults: defaults).addWhatever(isIn: [outer])
        #expect(result.speaksForItself)
    }

    @Test func offersToAddAFolderWithNoProjects() async throws {
        let empty = try makeFolder("empty")
        let store = ProjectStore(defaults: defaults)
        let result = await store.addWhatever(isIn: [empty])

        #expect(store.projects.isEmpty && store.parentFolders.isEmpty)
        #expect(result.title == "No projects found")
        guard case .emptyFolders(let folders)? = result.offer else { Issue.record("No offer"); return }
        store.add(folders.map(\.folder))
        #expect(store.projects.map(\.name) == ["empty"])
        #expect(await store.addWhatever(isIn: [empty]).title == "“empty” is already in the list")
    }

    @Test func saysWhatWasAlreadyListed() async throws {
        let alpha = try makeProject("work/alpha")
        let work = try makeFolder("work")
        let store = ProjectStore(defaults: defaults)
        _ = await store.addWhatever(isIn: [work])

        // Inside a watched folder, so it isn't added a second way.
        let again = await store.addWhatever(isIn: [alpha])
        #expect(again.title == "“alpha” is already in the list")
        #expect(!store.canRemove(try #require(store.projects.first)))

        _ = try makeProject("work/beta")
        let more = await store.addWhatever(isIn: [work])
        #expect(more.title == "Added “beta”")
        #expect(more.details.first == "1 more was already in the list.")
        #expect(store.parentFolders.count == 1)
    }

    @Test func keepsAProjectWithoutGitThatSitsInAWatchedFolder() async throws {
        _ = try makeProject("work/alpha")
        let plain = try makePackage("work/plain")
        let store = ProjectStore(defaults: defaults)
        _ = await store.addWhatever(isIn: [try makeFolder("work"), plain])

        #expect(store.projects.map(store.canRemove) == [false, true])
        #expect(ProjectStore(defaults: defaults).projects.map(\.name) == ["alpha", "plain"])
    }

    @Test func addsSeveralKindsAtOnce() async throws {
        _ = try makeProject("work/alpha")
        let picked = [try makeFolder("work"), try makeProject("work/alpha"), try makeProject("solo"), try makeFolder("empty")]
        let store = ProjectStore(defaults: defaults)
        let result = await store.addWhatever(isIn: picked)

        #expect(store.projects.map(\.name) == ["alpha", "solo"])
        #expect(result.title == "Added 2 projects")
        #expect(result.empty.map(\.name) == ["empty"])
    }

    @Test func givesUpOnAFolderThatIsTooBig() async throws {
        for number in 1...5 { _ = try makeFolder("big/\(number)") }
        let path = try #require(FolderSearch.path(of: root.appending(path: "big")))

        #expect(await FolderSearch.look(at: path, limits: .init(folders: 3)).stoppedEarly)
        #expect(await FolderSearch.look(at: path, limits: .init(time: .zero)).stoppedEarly)
        #expect(await !FolderSearch.look(at: path).stoppedEarly)
    }

    @Test func leavesPersonalFoldersInTheHomeFolderAlone() async throws {
        let home = try makeFolder("home")
        _ = try makeProject("home/Documents/private")
        _ = try makeProject("home/Developer/projects/site")
        _ = try makeProject("home/Developer/Documents/fine")
        let path = try #require(FolderSearch.path(of: home))
        let result = await FolderSearch.look(at: path, home: home)

        #expect(Set(result.holders.values.joined().map(\.name)) == ["site", "fine"])
        #expect(result.leftOutPersonalFolders)

        let documents = try #require(FolderSearch.path(of: home.appending(path: "Documents")))
        #expect(await FolderSearch.look(at: documents, home: home).holders.count == 1)
    }

    @Test func saysWhenAFolderCannotBeOpened() async throws {
        let locked = try makeFolder("locked")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path) }
        let result = await ProjectStore(defaults: defaults).addWhatever(isIn: [locked])

        #expect(result.title.hasPrefix("Couldn’t open"))
        #expect(result.offer == nil)
    }

    @Test func changesNothingInTheFoldersItSearches() async throws {
        let site = try makeProject("work/site")
        let marker = root.appending(path: "ran").path
        try Data(#"{"scripts":{"preinstall":"touch \#(marker)","dev":"touch \#(marker)"}}"#.utf8).write(to: site.appending(path: "package.json"))
        let before = try FileManager.default.subpathsOfDirectory(atPath: root.appending(path: "work").path)
        _ = await ProjectStore(defaults: defaults).addWhatever(isIn: [try makeFolder("work")])

        #expect(try FileManager.default.subpathsOfDirectory(atPath: root.appending(path: "work").path) == before)
        #expect(!FileManager.default.fileExists(atPath: marker))
    }

    @Test func takesOnlyFolders() throws {
        let site = try makeProject("site"), file = root.appending(path: "notes.txt"), link = root.appending(path: "link")
        try Data().write(to: file)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: site)

        #expect(ProjectStore.canAdd(site))
        #expect(ProjectStore.canAdd(link))
        #expect(ProjectStore.canAdd(try makeFolder("empty")))
        #expect(!ProjectStore.canAdd(file))
        #expect(!ProjectStore.canAdd(try makeFolder("Some.app")))
        #expect(!ProjectStore.canAdd(root.appending(path: "missing")))
        #expect(!ProjectStore.canAdd(try #require(URL(string: "https://example.com"))))
    }
}
