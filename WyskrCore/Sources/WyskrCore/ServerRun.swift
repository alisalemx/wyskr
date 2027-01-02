import Darwin
import Foundation
import Observation
import Synchronization

/// A server that Wyskr started, from its start until everything in it has closed.
@MainActor
@Observable
public final class ServerRun {
    public enum State: Hashable, Sendable {
        case running
        case stopping
        /// It closed without being asked to. The code is what the program reported, and 0 means it had no complaint.
        case ended(code: Int32)
    }

    public let project: Project
    public let command: StartCommand
    public internal(set) var state = State.running
    /// The last part of what it printed. It's only ever in memory, because it can contain passwords or keys.
    public private(set) var output = ""
    /// Whether an earlier Wyskr started it and left it running. Nothing it prints reaches this one.
    public let isFromBefore: Bool

    /// Every process in it, including ones that moved to a session of their own.
    private(set) var members: Set<DevServer.ID> = []
    /// Also the ID of the session that everything it starts belongs to.
    @ObservationIgnored let root: pid_t
    @ObservationIgnored private let buffer = OutputBuffer()
    @ObservationIgnored private let reader: FileHandle?
    /// Held open, because some servers close when their input does. That also closes them if Wyskr crashes.
    @ObservationIgnored private let input: FileHandle?

    struct LaunchError: LocalizedError {
        let code: Int32
        var errorDescription: String? { String(cString: strerror(code)) }
    }

    init(project: Project, command: StartCommand, shell: String = ServerRun.shell) throws {
        self.project = project
        self.command = command
        isFromBefore = false

        let input = Pipe(), output = Pipe()
        let reader = output.fileHandleForReading
        self.input = input.fileHandleForWriting
        self.reader = reader

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_adddup2(&actions, input.fileHandleForReading.fileDescriptor, 0)
        posix_spawn_file_actions_adddup2(&actions, output.fileHandleForWriting.fileDescriptor, 1)
        posix_spawn_file_actions_adddup2(&actions, output.fileHandleForWriting.fileDescriptor, 2)
        posix_spawn_file_actions_addchdir(&actions, command.id.folder)

        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        var signals = sigset_t(), none = sigset_t()
        sigfillset(&signals)
        sigemptyset(&none)
        posix_spawnattr_setsigdefault(&attributes, &signals)
        posix_spawnattr_setsigmask(&attributes, &none)
        // Its own session, so everything it starts can be found again, and none of Wyskr's open files.
        posix_spawnattr_setflags(&attributes, Int16(
            POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK))

        // The person's own login shell, because that's where tools like nvm set up their paths. A startup file can
        // change folder, so it goes back to the right one before the command.
        // What the person typed goes to sh, like a package.json script does, because it can be more than one command.
        let line = command.isTyped ? "/bin/sh -c \(Self.quoted(command.line, for: shell))" : command.line
        let arguments = [shell, "-l", "-i", "-c", "cd \(Self.quoted(command.id.folder, for: shell)) && exec \(line)"]
        let environment = ProcessInfo.processInfo.environment.map { "\($0.key)=\($0.value)" }
        let argv = arguments.map { strdup($0) } + [nil]
        let envp = environment.map { strdup($0) } + [nil]
        defer { (argv + envp).forEach { free($0) } }

        var pid: pid_t = 0
        let code = posix_spawn(&pid, shell, &actions, &attributes, argv, envp)
        guard code == 0 else { throw LaunchError(code: code) }
        root = pid
        // The server has its own copies, and output only reads as finished once every copy is closed.
        try? input.fileHandleForReading.close()
        try? output.fileHandleForWriting.close()

        reader.readabilityHandler = { [buffer] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil } else { buffer.append(data) }
        }
    }

    /// Picks up a server that an earlier Wyskr left running. Nothing when it closed since.
    init?(_ left: Left) {
        project = Project(path: left.project)
        command = left.command
        isFromBefore = true
        root = left.root
        reader = nil
        input = nil
        members = left.members.filter { RunningProcess.info(of: $0.pid)?.id == $0 }
        if members.isEmpty { return nil }
    }

    private static func quoted(_ text: String, for shell: String) -> String {
        // Only fish gives a backslash a meaning inside single quotes.
        let text = shell.hasSuffix("/fish") ? text.replacing("\\", with: "\\\\") : text
        return "'" + text.replacing("'", with: "'\\''") + "'"
    }

    nonisolated static var shell: String {
        let shell = getpwuid(getuid()).map { String(cString: $0.pointee.pw_shell) } ?? ""
        return ["zsh", "bash", "fish"].contains(shell.split(separator: "/").last.map(String.init)) ? shell : "/bin/zsh"
    }

    /// Reads new output and looks at which processes are left. Returns the exit code once none are.
    func check() -> Int32? {
        let text = buffer.text
        if text != output { output = text }
        let running = RunningProcess.family(of: members, session: session)
        if running != members { members = running }
        guard members.isEmpty else { return nil }
        // Only the Wyskr that started it gets its exit code.
        if isFromBefore { return 0 }
        // Until this call, macOS can't give the root's process ID to another program.
        var status: Int32 = 0
        guard waitpid(root, &status, WNOHANG) != 0 else { return nil }
        let signal = status & 0x7f
        return signal == 0 ? (status >> 8) & 0xff : 128 + signal
    }

    func stop() async {
        _ = await RunningProcess.stop(members, session: session, force: true)
    }

    /// The session to find its processes by. For a server from before, macOS can give the same number to another program
    /// once the whole session is gone, so one of its known processes has to be in it still.
    private var session: pid_t? {
        !isFromBefore || members.contains { getsid($0.pid) == root && RunningProcess.info(of: $0.pid)?.id == $0 } ? root : nil
    }
}

extension ServerRun {
    /// What the next Wyskr needs to find a server that was left running. It never has any of the output.
    struct Left: Codable {
        let project: String
        let command: StartCommand
        let root: pid_t
        let members: Set<DevServer.ID>
    }

    /// Lets it go on without Wyskr, which can quit right after. Nothing when it closed already or can't go on.
    func leave() -> Left? {
        members = RunningProcess.family(of: members, session: session)
        guard !members.isEmpty else { return nil }
        if let reader, let input {
            guard Self.startDrain(from: reader, holding: input) else { return nil }
            reader.readabilityHandler = nil
            try? reader.close()
            try? input.close()
        }
        return Left(project: project.path, command: command, root: root, members: members)
    }

    /// A server closes or hangs when nobody reads what it prints, so macOS's own `cat` reads it from here on and throws it
    /// away. It also holds the server's input open, and ends by itself when the server does.
    private static func startDrain(from reader: FileHandle, holding input: FileHandle) -> Bool {
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_adddup2(&actions, reader.fileDescriptor, 0)
        posix_spawn_file_actions_addopen(&actions, 1, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addinherit_np(&actions, input.fileDescriptor)

        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        // Its own session, because macOS closes what's left of an app's own group when the app quits.
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT))

        let argv = [strdup("cat"), nil]
        defer { argv.forEach { free($0) } }
        var pid: pid_t = 0
        return posix_spawn(&pid, "/bin/cat", &actions, &attributes, argv, nil) == 0
    }
}

/// Keeps the end of the output, and drops the codes that colour text in a terminal.
final class OutputBuffer: Sendable {
    private static let limit = 64 * 1024
    private struct Content {
        var data = Data()
        /// Nothing when there's been new output since it was made.
        var text: String? = ""
    }
    private let content = Mutex(Content())

    func append(_ new: Data) {
        content.withLock {
            $0.data.append(new)
            if $0.data.count > Self.limit { $0.data = Data($0.data.suffix(Self.limit)) }
            $0.text = nil
        }
    }

    /// Only made again after new output, because it's asked for several times a second and most servers are quiet.
    var text: String {
        content.withLock {
            if let text = $0.text { return text }
            let text = Self.plain($0.data)
            $0.text = text
            return text
        }
    }

    /// Goes through the bytes itself, because a regular expression takes a hundred times as long on a full output.
    private static func plain(_ data: Data) -> String {
        let bytes = Array(String(decoding: data, as: UTF8.self).utf8)
        var plain: [UInt8] = []
        plain.reserveCapacity(bytes.count)
        var index = 0, endsInReturn = false
        while index < bytes.count {
            switch bytes[index] {
            case 0x1B:
                if let end = endOfCode(in: bytes, at: index) {
                    index = end
                    continue
                }
                plain.append(0x1B)
            case UInt8(ascii: "\n") where endsInReturn:
                // A return with a new line after it is one line break.
                endsInReturn = false
                index += 1
                continue
            case UInt8(ascii: "\r"):
                plain.append(UInt8(ascii: "\n"))
            case let byte:
                plain.append(byte)
            }
            endsInReturn = bytes[index] == UInt8(ascii: "\r")
            index += 1
        }
        return String(decoding: plain, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Where the text goes on after the code that starts here. Nothing when it isn't a whole code.
    private static func endOfCode(in bytes: [UInt8], at start: Int) -> Int? {
        var index = start + 1
        guard index < bytes.count else { return nil }
        switch bytes[index] {
        // Colours and moving around: numbers, then at most a few signs, then one letter.
        case UInt8(ascii: "["):
            index += 1
            while index < bytes.count, (0x30...0x3F).contains(bytes[index]) { index += 1 }
            while index < bytes.count, (0x20...0x2F).contains(bytes[index]) { index += 1 }
            return index < bytes.count && (0x40...0x7E).contains(bytes[index]) ? index + 1 : nil
        // Titles and links, which end with a bell or with an escape and a backslash.
        case UInt8(ascii: "]"):
            index += 1
            while index < bytes.count, bytes[index] != 0x07, bytes[index] != 0x1B { index += 1 }
            guard index < bytes.count else { return nil }
            if bytes[index] == 0x07 { return index + 1 }
            return index + 1 < bytes.count && bytes[index + 1] == UInt8(ascii: "\\") ? index + 2 : nil
        case 0x40...0x5A, 0x5C, 0x5E, 0x5F:
            return index + 1
        default:
            return nil
        }
    }
}
