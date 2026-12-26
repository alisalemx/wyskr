import Foundation

/// A folder on disk. Its full path is what tells two apart.
public protocol Folder: Identifiable, Hashable, Sendable {
    var path: String { get }
}

extension Folder {
    /// Whether the path is this folder or something inside it.
    func contains(_ other: String) -> Bool {
        other == path || other.hasPrefix(path.hasSuffix("/") ? path : path + "/")
    }

    public var id: String { path }
    public var folder: URL { URL(filePath: path, directoryHint: .isDirectory) }
    public var name: String { folder.lastPathComponent }
    /// The path with the home folder shortened to `~`.
    public var displayPath: String { (path as NSString).abbreviatingWithTildeInPath }
}

/// A folder the person wants Wyskr to show.
public struct Project: Folder {
    public let path: String

    public init(path: String) {
        self.path = path
    }
}

/// A folder that holds projects. Wyskr shows every Git project directly inside it.
public struct ParentFolder: Folder {
    public let path: String

    public init(path: String) {
        self.path = path
    }
}
