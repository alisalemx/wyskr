import Darwin
import Foundation
import Testing
@testable import WyskrCore

/// Made-up processes, so the rules can be tested without starting any.
struct DevServerMatchingTests {
    private let site = Project(path: "/work/site")

    private func listener(
        _ pid: Int32, parent: Int32 = 1, group: UInt32 = 1, in folder: String = "/work/site",
        running program: Program = Program(path: "/opt/homebrew/bin/node", arguments: ["node"]), ledBy leader: Program? = nil,
        startedBy ancestors: [Listener.Ancestor] = [],
        _ sockets: (handle: UInt64, port: UInt16)...
    ) -> Listener {
        Listener(
            id: .init(pid: pid, started: 0), parent: parent, group: group, program: program, leader: leader, folder: folder,
            sockets: sockets.map { .init(handle: $0.handle, address: ServerAddress(host: "localhost", port: $0.port)) },
            ancestors: ancestors
        )
    }

    private func addresses(_ listeners: [Listener]) -> [[String]] {
        (DevServer.match(listeners, to: [site])[site.id] ?? []).map { $0.addresses.map(\.text) }
    }

    @Test func matchesTheProjectFolderAndFoldersInsideIt() {
        #expect(addresses([listener(10, (1, 3000)), listener(11, in: "/work/site/web", (2, 3001))])
            == [["localhost:3000"], ["localhost:3001"]])
    }

    @Test func leavesOutFoldersThatOnlyStartTheSame() {
        #expect(addresses([listener(10, in: "/work/site-old", (1, 3000)), listener(11, in: "/work", (2, 3001))]).isEmpty)
    }

    @Test func picksTheInnermostProject() {
        let inner = Project(path: "/work/site/packages/app")
        let found = DevServer.match([listener(10, in: "/work/site/packages/app/src", (1, 3000))], to: [site, inner])
        #expect(found.keys.sorted() == [inner.id])
    }

    @Test func showsAServerOnBothKindsOfLocalhostOnce() {
        #expect(addresses([listener(10, (1, 8787), (2, 8787))]) == [["localhost:8787"]])
    }

    @Test func showsASharedSocketOnce() {
        let parent = listener(10, (1, 8000))
        let worker = listener(11, parent: 10, (1, 8000))
        let found = DevServer.match([worker, parent], to: [site])[site.id]
        #expect(found?.map(\.id.pid) == [10])
    }

    @Test func hidesHelperPortsOfToolsStartedTogether() {
        #expect(addresses([
            listener(10, group: 5, (1, 54681)),
            listener(11, parent: 10, group: 5, (2, 8787), (3, 9229)),
            listener(12, parent: 10, group: 5, (4, 54685)),
        ]) == [["localhost:8787"]])
    }

    @Test func showsARandomPortWhenItIsTheOnlyOne() {
        #expect(addresses([listener(10, group: 5, (1, 54681)), listener(11, group: 6, (2, 3000))])
            == [["localhost:3000"], ["localhost:54681"]])
    }

    @Test(arguments: [
        Program(path: "/Users/me/Library/claude.app/Contents/MacOS/claude", arguments: ["/Users/me/Library/claude.app/Contents/MacOS/claude"]),
        Program(path: "/Users/me/.local/share/claude/versions/2.1.0", arguments: ["claude", "--resume"]),
        Program(path: "/opt/homebrew/bin/node", arguments: ["node", "/opt/homebrew/bin/gemini"]),
        Program(path: "/opt/homebrew/bin/node", arguments: ["node", "/opt/homebrew/lib/node_modules/@openai/codex/bin/codex.js"]),
    ])
    func leavesOutCodingAgentsOnAnyPort(agent: Program) {
        #expect(DevServer.match([listener(10, running: agent, (1, 56254)), listener(11, running: agent, (2, 4096))], to: [site]).isEmpty)
    }

    @Test func leavesOutAnAppAndTheHelpersItRuns() {
        let editor = Program(path: "/Applications/Editor.app/Contents/MacOS/Editor", arguments: [])
        #expect(addresses([listener(10, running: editor, (1, 56254)), listener(11, ledBy: editor, (2, 56255))]).isEmpty)
        // A port somebody chose is most likely a server.
        #expect(addresses([listener(11, ledBy: editor, (2, 3000))]) == [["localhost:3000"]])
    }

    @Test func showsAServerThatAnAgentStarted() {
        let agent = Program(path: "/opt/homebrew/bin/claude", arguments: ["claude"])
        let shell = Program(path: "/bin/zsh", arguments: ["/bin/zsh", "-c", "npm run dev"])
        #expect(addresses([
            listener(10, group: 10, running: agent, (1, 56254)),
            listener(11, parent: 10, group: 11, ledBy: shell, (2, 5173)),
            listener(12, parent: 10, group: 12, ledBy: shell, (3, 56300)),
        ]) == [["localhost:5173"], ["localhost:56300"]])
    }

    @Test(arguments: [
        Program(path: "/work/site/bin/claude", arguments: ["bin/claude"]),
        Program(path: "/opt/homebrew/bin/node", arguments: ["node", "/work/site/gemini.js"]),
        Program(path: "/opt/homebrew/bin/node", arguments: ["node", "server.js", "claude"]),
        Program(path: "/work/site/dist/Site.app/Contents/MacOS/Site", arguments: []),
        Program(path: "/Library/Python.framework/Versions/3.13/Resources/Python.app/Contents/MacOS/Python", arguments: ["python3", "-m", "http.server", "0"]),
    ])
    func showsServersThatOnlyLookLikeTools(server: Program) {
        #expect(addresses([listener(10, running: server, (1, 56254))]) == [["localhost:56254"]])
    }

    private let commands = [
        ("/work/site", "dev", "node both.js"), ("/work/site", "dev:api", "mkdir -p out && wrangler dev"),
        ("/work/site/web", "dev", "cd . && vite"),
    ].map { folder, script, text in
        StartCommand(id: .init(folder: folder, script: script), name: "\(folder) \(script)", line: "npm run \(script)", scripts: [.init(name: script, text: text)])
    }

    /// The name of the script that a server is matched with, given what started it, the closest one first.
    private func script(in folder: String = "/work/site", startedBy chain: (arguments: [String], folder: String)...) -> String? {
        let ancestors = chain.enumerated().map { index, program in
            Listener.Ancestor(
                id: .init(pid: Int32(100 + index), started: 0),
                program: Program(path: "/bin/" + (program.arguments[0].split(separator: "/").last ?? ""), arguments: program.arguments),
                folder: program.folder
            )
        }
        return listener(10, in: folder, startedBy: ancestors, (1, 3000)).script(from: commands, in: site)?.command.name
    }

    @Test(arguments: [
        ["npm run dev --port 4340", "", ""], ["node", "/opt/homebrew/bin/npm", "run", "dev"], ["node", "/opt/homebrew/bin/pnpm", "dev"],
        ["node", "/work/site/.yarn/releases/yarn-4.1.0.cjs", "dev"], ["/opt/homebrew/bin/bun", "run", "dev"],
    ])
    func namesTheScriptAPackageManagerRuns(arguments: [String]) {
        #expect(script(startedBy: (arguments, "/work/site")) == "/work/site dev")
    }

    @Test(arguments: [
        ["npm exec dev"], ["npm install dev"], ["npm", "dev"], ["npm run build"], ["node", "dev"], ["pnpm", "--filter", "web", "dev"],
        ["vim", "npm run dev"], ["npm", "run"], [""], ["zsh", "-c", "npm run dev"],
    ])
    func namesNothingForOtherCommands(arguments: [String]) {
        #expect(script(startedBy: (arguments, "/work/site")) == nil)
    }

    @Test func namesTheFirstScriptWhenOneRunsAnother() {
        #expect(script(startedBy: (["npm run dev:api"], "/work/site"), (["node", "both.js"], "/work/site"), (["npm run dev"], "/work/site"))
            == "/work/site dev")
    }

    @Test func doesNotLookPastAnAgentOrAnApp() {
        #expect(script(startedBy: (["/opt/homebrew/bin/claude"], "/work/site"), (["npm run dev"], "/work/site")) == nil)
    }

    @Test func needsTheFoldersToAgree() {
        // `npm run dev -w web`, seen from the project's folder.
        #expect(script(in: "/work/site/web", startedBy: (["npm run dev"], "/work/site")) == nil)
        #expect(script(startedBy: (["npm run dev"], "/elsewhere")) == nil)
        // What the shell was given settles it, also after the script changed folder.
        #expect(script(in: "/work/site/web", startedBy: (["sh", "-c", "cd . && vite --open"], "/work/site/web"), (["npm run dev"], "/work/site"))
            == "/work/site/web dev")
        #expect(script(startedBy: (["sh", "-c", "mkdir -p out && wrangler dev"], "/work/site/out"), (["npm run dev:api"], "/work/site"))
            == "/work/site dev:api")
        #expect(script(startedBy: (["sh", "-c", "an older version of it"], "/work/site"), (["npm run dev"], "/work/site")) == nil)
    }

    @Test func writesAnIPv6AddressSoABrowserCanOpenIt() {
        let address = ServerAddress(host: "fd00::1", port: 3000)
        #expect(address.text == "[fd00::1]:3000")
        #expect(address.url?.port == 3000)
    }
}

/// Real programs started by the test, in a throwaway folder.
@MainActor
final class RunningServerTests {
    private let project: Project
    private let root: URL
    private var processes: [Process] = []

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "wyskr-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root.appending(path: "web"), withIntermediateDirectories: true)
        project = Project(path: try #require(try root.resourceValues(forKeys: [.canonicalPathKey]).canonicalPath))
    }

    deinit {
        for process in processes where process.isRunning { process.terminate() }
        try? FileManager.default.removeItem(at: root)
    }

    /// `nc` comes with macOS, and `-k` keeps it listening.
    private func start(_ arguments: String...) throws -> Process {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/nc")
        process.arguments = arguments
        process.currentDirectoryURL = root.appending(path: "web")
        process.standardInput = Pipe()
        try process.run()
        processes.append(process)
        return process
    }

    private func freePort() throws -> UInt16 {
        let socket = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(socket) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let result = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(socket, $0, length) == 0 && getsockname(socket, $0, &length) == 0
            }
        }
        try #require(result)
        return UInt16(bigEndian: address.sin_port)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(50)) }
        #expect(condition())
    }

    @Test func findsAServerAndDropsItWhenItStops() async throws {
        let port = try freePort()
        let process = try start("-k", "-l", "127.0.0.1", "\(port)")
        func found() -> [DevServer] { DevServer.running(in: [project])[project.id] ?? [] }

        try await waitUntil { !found().isEmpty }
        let server = try #require(found().first)
        #expect(server.addresses.map(\.text) == ["localhost:\(port)"])
        #expect(server.id.pid == process.processIdentifier)
        #expect(server.program == "nc")
        #expect(server.folder == project.path + "/web")

        process.terminate()
        try await waitUntil { found().isEmpty }
    }

    @Test func ignoresAProgramThatOnlyConnects() async throws {
        let port = try freePort()
        let server = try start("-k", "-l", "127.0.0.1", "\(port)")
        try await waitUntil { DevServer.running(in: [project])[project.id]?.count == 1 }
        let client = try start("127.0.0.1", "\(port)")
        try await Task.sleep(for: .milliseconds(300))

        #expect(client.isRunning)
        #expect(DevServer.running(in: [project])[project.id]?.map(\.id.pid) == [server.processIdentifier])
    }

    @Test func knowsWhetherAnythingIsRunning() async throws {
        let store = ProjectStore(defaults: try #require(UserDefaults(suiteName: root.appending(path: "settings").path)))
        store.add([root])
        let monitor = ServerMonitor(store: store)
        #expect(!monitor.isAnyRunning)

        let process = try start("-k", "-l", "127.0.0.1", "\(try freePort())")
        try await waitUntil { monitor.isAnyRunning }

        process.terminate()
        try await waitUntil { !monitor.isAnyRunning }
    }
}
