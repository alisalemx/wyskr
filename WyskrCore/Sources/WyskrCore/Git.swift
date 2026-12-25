import Foundation

/// Runs Git so that it can only read.
///
/// macOS stops it from writing a file, using the network, or starting another program, whatever a project's settings say.
/// `git --no-optional-locks` isn't enough by itself, because Git still updates the date on a split index when it reads one.
struct Git {
    enum Failure: Error {
        case failed, tookTooLong
    }

    private static let sandbox = """
        (version 1)
        (allow default)
        (deny network*)
        (deny file-write*)
        (allow file-write-data (literal "/dev/null"))
        (deny process-exec*)
        (allow process-exec (literal (param "GIT")))
        """

    /// The full path with links resolved, because the sandbox compares it with the real file.
    let program: String

    /// Looks in the usual places. It leaves out `/usr/bin/git`, because that one opens an install window when Apple's developer tools are missing.
    static func find() -> Git? {
        [
            "/opt/homebrew/bin/git",
            "/usr/local/bin/git",
            "/var/db/xcode_select_link/usr/bin/git",
            "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
            "/Library/Developer/CommandLineTools/usr/bin/git",
        ]
        .first { FileManager.default.isExecutableFile(atPath: $0) }
        .flatMap { path in
            guard let real = realpath(path, nil) else { return nil }
            defer { free(real) }
            return Git(program: String(cString: real))
        }
    }

    /// What Git prints. `settings` win over the project's own.
    func run(
        _ arguments: [String], in folder: String, settings: [(name: String, value: String)] = [],
        timeout: TimeInterval = 30
    ) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            // Its own thread, because it waits, and a slow drive could otherwise hold up the rest of the app.
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result {
                    try wait(for: arguments, in: folder, settings: settings, timeout: timeout)
                })
            }
        }
    }

    private func wait(
        for arguments: [String], in folder: String, settings: [(name: String, value: String)], timeout: TimeInterval
    ) throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/sandbox-exec")
        process.arguments = ["-D", "GIT=\(program)", "-p", Self.sandbox, program, "--no-optional-locks", "-C", folder]
            + arguments
        process.environment = environment(for: folder, settings: settings)
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let output = Pipe()
        process.standardOutput = output
        try process.run()

        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        timer.setEventHandler { process.terminate() }
        timer.schedule(deadline: .now() + timeout)
        timer.resume()
        defer { timer.cancel() }

        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationReason == .exit else { throw Failure.tookTooLong }
        guard process.terminationStatus == 0 else { throw Failure.failed }
        return String(decoding: data, as: UTF8.self)
    }

    /// Starts clean, so a variable like `GIT_DIR` that Wyskr was opened with can't point Git somewhere else.
    private func environment(for folder: String, settings: [(name: String, value: String)]) -> [String: String] {
        let own = ProcessInfo.processInfo.environment
        var environment = [
            "HOME": NSHomeDirectory(),
            "LC_ALL": "C",
            "GIT_NO_LAZY_FETCH": "1",
            // Keeps Git from using a repo further up, like one that covers the whole home folder.
            "GIT_CEILING_DIRECTORIES": (folder as NSString).deletingLastPathComponent,
            "GIT_CONFIG_COUNT": "\(settings.count)",
        ]
        environment["XDG_CONFIG_HOME"] = own["XDG_CONFIG_HOME"]
        // Passed this way and not with `-c`, because `-c` misreads a name with "=" in it.
        for (index, setting) in settings.enumerated() {
            environment["GIT_CONFIG_KEY_\(index)"] = setting.name
            environment["GIT_CONFIG_VALUE_\(index)"] = setting.value
        }
        return environment
    }
}
