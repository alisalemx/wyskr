import Foundation

/// Runs a program to its end and collects what it prints. What it says about errors is thrown away, because it can hold private details.
enum Command {
    struct TookTooLong: Error {}

    /// The variables are the only ones the program gets, so nothing Wyskr was opened with can change what it does.
    static func run(
        _ program: String, _ arguments: [String], environment: [String: String], input: Data? = nil, timeout: TimeInterval
    ) async throws -> (status: Int32, output: Data) {
        try await withCheckedThrowingContinuation { continuation in
            // Its own thread, because it waits, and a slow drive could otherwise hold up the rest of the app.
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result {
                    try wait(for: program, arguments, environment: environment, input: input, timeout: timeout)
                })
            }
        }
    }

    private static func wait(
        for program: String, _ arguments: [String], environment: [String: String], input: Data?, timeout: TimeInterval
    ) throws -> (status: Int32, output: Data) {
        let process = Process()
        process.executableURL = URL(filePath: program)
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = URL(filePath: "/")
        process.standardError = FileHandle.nullDevice
        let output = Pipe()
        process.standardOutput = output
        let source = input.map { _ in Pipe() }
        process.standardInput = source ?? FileHandle.nullDevice
        try process.run()

        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        timer.setEventHandler { process.terminate() }
        timer.schedule(deadline: .now() + timeout)
        timer.resume()
        defer { timer.cancel() }

        if let input, let writer = source?.fileHandleForWriting {
            // Without this, a program that closes early would end Wyskr too.
            _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
            try? writer.write(contentsOf: input)
            try? writer.close()
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationReason == .exit else { throw TookTooLong() }
        return (process.terminationStatus, data)
    }
}
