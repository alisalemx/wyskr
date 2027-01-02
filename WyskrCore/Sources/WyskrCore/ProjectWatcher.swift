import CoreServices
import Foundation
import Synchronization

/// Knows which projects had a file change, so Git only has to read those. It asks macOS, which already keeps track of that,
/// and never opens a project's files. macOS only tells it about folders, so a change Git ignores counts too.
final class ProjectWatcher: Sendable {
    /// On a drive in another computer, macOS doesn't see what others change, so these always count as changed.
    private let unwatched: Set<Project>
    private let changes: Changes
    private nonisolated(unsafe) let stream: FSEventStreamRef?

    /// Tells one folder from another that's at the same path later.
    private struct Place: Equatable {
        let device: dev_t, file: ino_t

        /// Nothing when there's no such folder.
        init?(_ path: String) {
            var info = stat()
            guard stat(path, &info) == 0 else { return nil }
            (device, file) = (info.st_dev, info.st_ino)
        }
    }

    /// Collects what macOS says, which comes on a queue of its own.
    private final class Changes: Sendable {
        /// The folders that decide each project's status.
        let folders: [Project: [String]]
        let projects = Mutex<Set<Project>>([])
        /// Which folder was at each project's path the last time it was asked.
        let places: Mutex<[Project: Place?]>

        init(folders: [Project: [String]]) {
            self.folders = folders
            places = Mutex(Dictionary(uniqueKeysWithValues: folders.keys.map { ($0, Place($0.path)) }))
        }

        /// Every project when there's no path, because macOS couldn't say where something changed.
        func add(_ path: String?) {
            let changed = folders.filter { _, folders in
                guard let path else { return true }
                return folders.contains { ParentFolder(path: $0).contains(path) }
            }
            projects.withLock { $0.formUnion(changed.keys) }
        }
    }

    /// Off the main thread, because a slow drive can take a while to answer.
    @concurrent
    static func watching(_ projects: [Project]) async -> ProjectWatcher { ProjectWatcher(projects) }

    private init(_ projects: [Project]) {
        let folders = Dictionary(projects.map { project in
            (project, [project.path, Self.repoFolder(of: project)].compactMap(Self.realPath))
        }) { first, _ in first }
        changes = Changes(folders: folders)
        stream = Self.start(Set(folders.values.joined()), changes)
        unwatched = stream == nil ? Set(projects) : Set(projects.filter { !(folders[$0] ?? []).allSatisfy(Self.isOnThisMac) })
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }

    /// The projects where something changed since the last time it was asked, up to a moment ago.
    func takeChanged() -> Set<Project> {
        let changed = changes.projects.withLock { projects in
            defer { projects = [] }
            return projects
        }
        return changed.union(unwatched).union(takeMoved())
    }

    /// The projects whose folder was moved, deleted, or put back. macOS only tells about changes inside a folder. It could
    /// tell about these too, but then it keeps every folder above each project open, and an app can only have 256 files open.
    private func takeMoved() -> [Project] {
        changes.places.withLock { places in
            // Not the others, because a drive in another computer can take a while to answer.
            places.keys.filter { !unwatched.contains($0) }.filter { project in
                let place = Place(project.path)
                defer { places[project] = .some(place) }
                return places[project] != .some(place)
            }
        }
    }

    /// How long macOS collects changes before it passes them on, in seconds. Short, so a turn rarely just misses one.
    private static let latency = 0.2

    private static func start(_ folders: Set<String>, _ changes: Changes) -> FSEventStreamRef? {
        guard !folders.isEmpty else { return nil }
        // macOS keeps and lets go of it by itself, also when it can't make the stream. Letting go of it here too would crash.
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(changes).toOpaque(),
            retain: { $0.map { UnsafeRawPointer(Unmanaged<Changes>.fromOpaque($0).retain().toOpaque()) } },
            release: { $0.map { Unmanaged<Changes>.fromOpaque($0).release() } }, copyDescription: nil)
        let stream = FSEventStreamCreate(nil, { _, info, count, paths, flags, _ in
            guard let info else { return }
            let changes = Unmanaged<Changes>.fromOpaque(info).takeUnretainedValue()
            let paths = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
            for index in 0..<count {
                // Any flag means that it lost track, or that a drive came or went.
                changes.add(flags[index] == UInt32(kFSEventStreamEventFlagNone) ? String(cString: paths[index]).withoutEndingSlash : nil)
            }
        }, &context, Array(folders) as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency,
        FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone))
        guard let stream else { return nil }
        FSEventStreamSetDispatchQueue(stream, DispatchQueue(label: "ca.fluffypixel.wyskr.changes", qos: .utility))
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return nil
        }
        return stream
    }

    /// Where Git keeps the project's branches and fetches. A worktree or a submodule has that outside its own folder.
    static func repoFolder(of project: Project) -> String {
        var own = project.folder.appending(path: ".git", directoryHint: .isDirectory)
        if let line = smallFile(own), line.hasPrefix("gitdir: ") {
            own = URL(filePath: String(line.dropFirst(8)), directoryHint: .isDirectory, relativeTo: project.folder)
        }
        guard let common = smallFile(own.appending(path: "commondir")) else { return own.path }
        return URL(filePath: common, directoryHint: .isDirectory, relativeTo: own).path
    }

    /// The text in a file of one line. Nothing for anything but a real file, because reading a pipe could wait forever.
    private static func smallFile(_ url: URL) -> String? {
        var info = stat()
        guard stat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size < 64 * 1024,
              let data = try? Data(contentsOf: URL(filePath: url.path)) else { return nil }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
    }

    /// The way macOS writes the path when it says that something changed. Nothing when it doesn't exist.
    private static func realPath(_ path: String) -> String? {
        guard let real = realpath(path, nil) else { return nil }
        defer { free(real) }
        return String(cString: real)
    }

    private static func isOnThisMac(_ path: String) -> Bool {
        (try? URL(filePath: path).resourceValues(forKeys: [.volumeIsLocalKey]))?.volumeIsLocal == true
    }
}

private extension String {
    var withoutEndingSlash: String { count > 1 && hasSuffix("/") ? String(dropLast()) : self }
}
