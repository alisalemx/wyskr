import Darwin
import Foundation
import Synchronization

/// Remembers each project's start commands, and only looks for them again when one of the folders or package.json files
/// they came from changed. Checking that is much less work than opening them all every two seconds. What runs is never
/// taken from here, because `ServerMonitor.currentCommands` reads it again right before a start.
final class FoundCommands: Sendable {
    /// Changes whenever the file or folder does.
    private struct Stamp: Equatable {
        let device, file: UInt64
        let changed, modified: [Int]

        /// Nothing when there's no such file.
        init?(_ path: String) {
            var info = stat()
            guard stat(path, &info) == 0 else { return nil }
            device = UInt64(truncatingIfNeeded: info.st_dev)
            file = info.st_ino
            changed = [info.st_ctimespec.tv_sec, info.st_ctimespec.tv_nsec]
            modified = [info.st_mtimespec.tv_sec, info.st_mtimespec.tv_nsec]
        }
    }

    private struct Entry {
        let commands: [StartCommand]
        let stamps: [(path: String, stamp: Stamp?)]
        let time: ContinuousClock.Instant
    }

    /// Looks again after this long in any case, for a change that leaves no trace, like one behind a link.
    private static let longest: Duration = .seconds(60)

    private let entries = Mutex<[Project.ID: Entry]>([:])

    func commands(in projects: [Project]) -> [Project.ID: [StartCommand]] {
        let known = entries.withLock { $0 }
        let updated = Dictionary(projects.map { ($0.id, Self.entry(for: $0, known: known[$0.id])) }) { first, _ in first }
        entries.withLock { $0 = updated }
        return updated.mapValues(\.commands)
    }

    private static func entry(for project: Project, known: Entry?) -> Entry {
        let now = ContinuousClock.now
        if let known, now - known.time < longest, known.stamps.allSatisfy({ Stamp($0.path) == $0.stamp }) { return known }
        var stamps: [(path: String, stamp: Stamp?)] = []
        let commands = StartCommand.found(in: project) { folder in
            // Before the folder is read, so a change during that is noticed next time.
            for path in [folder.path(percentEncoded: false), folder.appending(path: "package.json").path(percentEncoded: false)] {
                stamps.append((path, Stamp(path)))
            }
        }
        return Entry(commands: commands, stamps: stamps, time: now)
    }
}
