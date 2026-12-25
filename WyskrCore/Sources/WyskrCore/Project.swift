import Foundation

/// A folder the person wants Wyskr to show.
public struct Project: Identifiable, Hashable, Sendable {
    /// The folder's full path, which is also what tells two projects apart.
    public let path: String

    public init(path: String) {
        self.path = path
    }

    public var id: String { path }
    public var folder: URL { URL(filePath: path, directoryHint: .isDirectory) }
    public var name: String { folder.lastPathComponent }
}
