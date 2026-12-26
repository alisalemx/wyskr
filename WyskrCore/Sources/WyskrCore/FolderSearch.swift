import Foundation

/// Looks at folders on disk. It only reads names, so nothing in a folder can run, and it never follows a link inside one.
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
        parents.reduce(into: []) { projects, parent in
            projects.formUnion((subfolders(of: parent.folder) ?? []).filter(isGitProject).compactMap(project))
        }
    }

    // MARK: Looking at a folder that was picked

    /// How far a search goes before it gives up, so picking a whole disk can't keep it busy.
    struct Limits {
        /// Three reaches `~/Developer/projects/site` from the home folder.
        var depth = 3
        var folders = 20_000
        var time = Duration.seconds(5)
    }

    struct Result {
        /// It uses Git or has a package.json, so it's a project and not a folder of them.
        var isProject = false
        var usesGit = false
        /// The folders that hold Git projects directly. For a project, only itself, when other projects sit inside it.
        var holders: [ParentFolder: Set<Project>] = [:]
        var couldRead = true
        var stoppedEarly = false
        /// Personal folders in the home folder that it didn't open.
        var leftOutPersonalFolders = false
    }

    /// Works out what a folder is: a project, or a folder with projects somewhere inside it.
    /// It never looks inside a project it finds, so copies and dependencies stay out.
    @concurrent
    static func look(
        at path: String, limits: Limits = Limits(), home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) async -> Result {
        var result = Result()
        let top = URL(filePath: path, directoryHint: .isDirectory)
        result.isProject = isProject(top)
        result.usesGit = isGitProject(top)
        guard let first = subfolders(of: top) else {
            result.couldRead = false
            return result
        }
        if result.isProject {
            let inside = first.filter(isGitProject)
            // A `.git` file is a submodule or a worktree, which belongs to this project.
            if inside.contains(where: hasOwnGitFolder) {
                result.holders[ParentFolder(path: path)] = Set(inside.compactMap(project))
            }
            return result
        }

        let home = Self.path(of: home)
        let deadline = ContinuousClock.now + limits.time
        var checked = 0
        var level = [top]
        for _ in 0..<limits.depth {
            var next: [URL] = []
            for folder in level {
                for child in subfolders(of: folder) ?? [] {
                    checked += 1
                    if checked > limits.folders || ContinuousClock.now > deadline {
                        result.stoppedEarly = true
                        return result
                    }
                    if folder.path(percentEncoded: false).trimmingSlash == home, personalFolders.contains(child.lastPathComponent) {
                        result.leftOutPersonalFolders = true
                    } else if isGitProject(child) {
                        if let project = project(child) {
                            result.holders[ParentFolder(path: (project.path as NSString).deletingLastPathComponent), default: []].insert(project)
                        }
                    } else if !isProject(child), child.lastPathComponent != "node_modules" {
                        next.append(child)
                    }
                }
            }
            level = next
        }
        return result
    }

    /// Opening these makes macOS ask for permission, one after another, so they only get searched when picked themselves.
    private static let personalFolders: Set = [
        "Applications", "Desktop", "Documents", "Downloads", "Library", "Movies", "Music", "Pictures", "Public",
    ]

    /// The visible folders directly inside, without apps and links. Nothing when the folder can't be read.
    private static func subfolders(of folder: URL) -> [URL]? {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey]
        let contents = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
        return contents?.filter {
            // A link isn't a directory here, even when it leads to one.
            guard let values = try? $0.resourceValues(forKeys: keys) else { return false }
            return values.isDirectory == true && values.isPackage != true
        }
    }

    private static func project(_ folder: URL) -> Project? {
        path(of: folder).map(Project.init(path:))
    }

    private static func isProject(_ folder: URL) -> Bool {
        isGitProject(folder) || has("package.json", in: folder)
    }

    /// `.git` is a folder in a normal project, and a file in a worktree or a submodule.
    private static func isGitProject(_ folder: URL) -> Bool { has(".git", in: folder) }

    private static func hasOwnGitFolder(_ folder: URL) -> Bool {
        (try? folder.appending(path: ".git").resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
    }

    private static func has(_ name: String, in folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: name).path(percentEncoded: false))
    }
}

private extension String {
    var trimmingSlash: String { count > 1 && hasSuffix("/") ? String(dropLast()) : self }
}
