import Foundation

/// Looks at folders on disk. It only reads.
enum FolderSearch {
    /// The folder's path as it is on disk, so a link or different capital letters can't add it twice.
    /// Nothing when it isn't a folder or doesn't exist.
    static func path(of url: URL) -> String? {
        guard url.isFileURL,
              let values = try? url.resolvingSymlinksInPath()
                  .resourceValues(forKeys: [.isDirectoryKey, .canonicalPathKey]),
              values.isDirectory == true
        else { return nil }
        return values.canonicalPath
    }

    /// The Git projects directly inside each folder. It runs off the main thread, so a slow drive can't freeze the app.
    @concurrent
    static func projects(in parents: [ParentFolder]) async -> Set<Project> {
        var projects: Set<Project> = []
        for parent in parents {
            let children = try? FileManager.default.contentsOfDirectory(
                at: parent.folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            for child in children ?? [] where isGitProject(child) {
                if let path = path(of: child) { projects.insert(Project(path: path)) }
            }
        }
        return projects
    }

    /// `.git` is a folder in a normal project, and a file in a worktree or a submodule.
    private static func isGitProject(_ folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: ".git").path)
    }
}
