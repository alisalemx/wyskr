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
        #expect(defaults.object(forKey: ProjectStore.key) == nil)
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
}
