import Foundation
import Testing
@testable import WyskrCore

/// Starts and stops real programs, only in a throwaway folder and only ones the test made.
@MainActor
final class ServerRunnerTests {
    private let root: URL
    private let project: Project
    private let defaults: UserDefaults
    private let store: ProjectStore
    private let monitor: ServerMonitor
    private let runner: ServerRunner
    private var outside: [Process] = []

    init() throws {
        // The space and the quote check that a folder's name can't break the command.
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "wyskr-tests-\(UUID().uuidString)/it's a site", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        root = folder.deletingLastPathComponent()
        defaults = try #require(UserDefaults(suiteName: root.appending(path: "settings").path))
        store = ProjectStore(defaults: defaults)
        store.add([folder])
        project = try #require(store.projects.first)
        monitor = ServerMonitor(store: store)
        runner = ServerRunner(monitor: monitor, defaults: defaults)
    }

    deinit {
        for process in outside where process.isRunning { process.terminate() }
        try? FileManager.default.removeItem(at: root)
    }

    private func write(_ scripts: [String: String], extra: [String: Any] = [:], in folder: String = "") throws {
        let package = extra.merging(["scripts": scripts]) { $1 }
        let place = project.folder.appending(path: folder, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: package).write(to: place.appending(path: "package.json"))
    }

    /// Port 0 asks macOS for a free one, so tests never fight over a port.
    private static func listen(then more: String = "") -> String {
        "node -e \"require('net').createServer().listen(0,'127.0.0.1',()=>console.log('ready'));\(more)\""
    }

    private func startOutside(_ code: String) throws -> Process {
        try startOutside("node", "-e", code)
    }

    private func startOutside(_ words: String...) throws -> Process {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/zsh")
        process.arguments = ["-l", "-i", "-c", "cd \"$1\" && shift && exec \"$@\"", "zsh", project.path] + words
        process.standardInput = Pipe()
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        outside.append(process)
        return process
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(50)) }
        #expect(condition())
    }

    private var command: StartCommand? { StartCommand.all(in: project).first }

    private func startApproved(_ script: String = "dev") throws -> ServerRun {
        let command = try #require(StartCommand.all(in: project).first { $0.id.script == script })
        #expect(runner.start(command.id, in: project, approving: command) == .started)
        return try #require(runner.run(of: command.id))
    }

    @Test func picksTheToolTheProjectUses() throws {
        try write(["dev": "vite", "predev": "node make.js", "build": "vite build"])
        #expect(command
            == StartCommand(id: .init(folder: project.path, script: "dev"), name: "dev", line: "npm run dev", scripts: [.init(name: "predev", text: "node make.js"), .init(name: "dev", text: "vite")]))
        try Data().write(to: project.folder.appending(path: "pnpm-lock.yaml"))
        #expect(command?.line == "pnpm run dev")
        try write(["start": "node ."], extra: ["packageManager": "yarn@4.1.0"])
        #expect(command?.line == "yarn run start")
        try write(["dev": "vite"], extra: ["packageManager": "rm -rf ~;@1"])
        #expect(command?.line == "pnpm run dev")
    }

    @Test func hasNothingToStartWithoutAScript() throws {
        #expect(command == nil)
        try write(["build": "vite build"])
        #expect(command == nil)
    }

    @Test func offersTheProjectsScriptsToPickFrom() throws {
        #expect(StartCommand.scripts(in: project).isEmpty)
        try write(["site": "node serve.js", "presite": "node make.js", "a; rm -rf ~": "no", "--help": "no"])
        #expect(StartCommand.scripts(in: project).map(\.line) == ["npm run presite", "npm run site"])
        // Setting one gives the same command as picking it.
        #expect(StartCommand.all(in: project, set: "npm run site") == [StartCommand.scripts(in: project)[1]])
    }

    @Test func knowsWhichScriptsATypedCommandRuns() throws {
        try write(["site": "node serve.js"])
        try write(["serve": "vite", "preserve": "node make.js"], in: "web")
        func scripts(_ line: String) -> [String] { StartCommand.command(for: line, in: project).scripts.map { "\($0.name): \($0.text)" } }
        #expect(scripts("PORT=80 npm run site -- --open") == ["site: node serve.js"])
        #expect(scripts("cd web && npm run serve") == ["preserve in web: node make.js", "serve in web: vite"])
        #expect(scripts("npm --prefix=web run serve") == ["preserve in web: node make.js", "serve in web: vite"])
        #expect(scripts("cd ./web/ && npm run serve") == ["preserve in web: node make.js", "serve in web: vite"])
        #expect(scripts("cd ../.. && npm run serve").isEmpty)
        #expect(scripts("python3 -m site").isEmpty)
    }

    @Test func remembersAndForgetsAStartCommand() async throws {
        try write(["site": "node serve.js"])
        let before = try FileManager.default.subpathsOfDirectory(atPath: project.path)
        store.setStartCommand("  npm run site \n", for: project)
        await monitor.look()
        #expect(monitor.commands(in: project).map(\.name) == ["site"])
        #expect(ProjectStore(defaults: defaults).startCommands == [project.path: "npm run site"])
        #expect(try FileManager.default.subpathsOfDirectory(atPath: project.path) == before)

        // A dev script that shows up later is listed too, and never twice.
        try write(["site": "node serve.js", "dev": "vite"])
        await monitor.look()
        #expect(monitor.commands(in: project).map(\.name) == ["site", "dev"])
        store.setStartCommand("npm run dev", for: project)
        await monitor.look()
        #expect(monitor.commands(in: project).map(\.name) == ["dev"])

        store.setStartCommand(nil, for: project)
        #expect(ProjectStore(defaults: defaults).startCommands.isEmpty)
    }

    @Test func asksBeforeATypedCommandAndAgainWhenItChanges() async throws {
        try write(["serve": Self.listen()], in: "web")
        // More than one command, with both kinds of quotes.
        let line = "echo \"it's on\" && cd web && npm run serve"
        store.setStartCommand(line, for: project)
        let id = StartCommand.ID(folder: project.path, script: line)
        guard case .needsApproval(let command) = runner.start(id, in: project) else { Issue.record("Started without asking"); return }
        #expect(command.line == line)
        #expect(runner.start(id, in: project, approving: command) == .started)
        let run = try #require(runner.run(of: id))
        try await waitUntil { !runner.servers(in: run).isEmpty }
        #expect(run.output.contains("it's on"))

        // Changing it leaves what's running alone, and it can still be stopped.
        store.setStartCommand("cd web && npm run serve", for: project)
        await monitor.look()
        #expect(runner.items(in: project).map(\.name) == ["cd web && npm run serve", line])
        await runner.stop(run)
        try await waitUntil { runner.run(of: id) == nil }

        guard case .needsApproval = runner.start(.init(folder: project.path, script: "cd web && npm run serve"), in: project)
        else { Issue.record("Started a changed command without asking"); return }
        // So does a change to the script it runs.
        store.setStartCommand(line, for: project)
        try write(["serve": "node other.js"], in: "web")
        guard case .needsApproval = runner.start(id, in: project) else { Issue.record("Started a changed script without asking"); return }
        // One that was removed can't start.
        store.setStartCommand(nil, for: project)
        guard case .failed = runner.start(id, in: project, approving: command) else { Issue.record("Started a removed command"); return }
    }

    @Test func findsEveryServerInTheProject() throws {
        try write(["dev": "both", "dev:site": "vite", "dev:api": "wrangler dev", "dev:x; rm -rf ~": "no", "build": "vite build"])
        try write(["dev": "vite"], in: "apps/web")
        try write(["start": "node ."], in: "api")
        try write(["dev": "vite"], in: "node_modules/tool")
        try write(["dev": "vite"], in: ".hidden/copy")
        try Data().write(to: project.folder.appending(path: "pnpm-lock.yaml"))
        let commands = StartCommand.all(in: project)
        #expect(commands.map(\.name) == ["dev", "dev:api", "dev:site", "api", "apps/web"])
        #expect(commands.last?.id.folder == project.path + "/apps/web")
        #expect(commands.last?.line == "pnpm run dev")
    }

    @Test func startsAndStopsEachServerByItself() async throws {
        try write(["dev:api": Self.listen(), "dev:site": Self.listen()])
        let api = try startApproved("dev:api")
        // A yes for one server doesn't cover another.
        let siteID = StartCommand.ID(folder: project.path, script: "dev:site")
        guard case .needsApproval = runner.start(siteID, in: project) else { Issue.record("Started without asking"); return }
        let site = try startApproved("dev:site")
        try await waitUntil { !runner.servers(in: api).isEmpty && !runner.servers(in: site).isEmpty }
        #expect(monitor.servers(in: project).count == 2)

        await runner.stop(api)
        try await waitUntil { runner.run(of: api.command.id) == nil }
        #expect(site.state == .running)
        #expect(monitor.servers(in: project).map(\.id) == runner.servers(in: site).map(\.id))
        await runner.stop(site)
    }

    @Test func saysWhetherItHasLookedAtAProject() async throws {
        #expect(!monitor.hasLooked(at: project))
        await monitor.look()
        #expect(monitor.hasLooked(at: project))

        let added = root.appending(path: "added", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: added, withIntermediateDirectories: true)
        store.add([added])
        let new = try #require(store.projects.first { $0.name == "added" })
        #expect(!monitor.hasLooked(at: new))
        await monitor.look()
        #expect(monitor.hasLooked(at: new))
    }

    @Test func listsAServerOnceAndKeepsItsPlace() async throws {
        try write(["dev:a": Self.listen(), "dev:b": Self.listen(then: "setTimeout(()=>process.exit(3),600)")])
        await monitor.look()
        let names = ["dev:a", "dev:b"]
        let ids = runner.items(in: project).map(\.id)
        #expect(runner.items(in: project).map(\.name) == names)
        #expect(runner.group(of: project) == .idle)

        let first = try startApproved("dev:a"), second = try startApproved("dev:b")
        #expect(runner.items(in: project).map(\.id) == ids)
        #expect(runner.group(of: project) == .running)

        try await waitUntil { second.hasEnded }
        #expect(runner.group(of: project) == .running)
        await runner.stop(first)
        try await waitUntil { runner.group(of: project) == .closed }
        #expect(runner.items(in: project).map(\.id) == ids)
        runner.dismiss(second)
        #expect(runner.group(of: project) == .idle)
    }

    private func groups(
        by grouping: ProjectGrouping = .activity, _ states: [String: GitState] = [:]
    ) -> [(kind: ProjectGroup, projects: [Project])] {
        runner.arrangement(of: store.projects, by: grouping, isReady: true) { states[$0.name] }.groups(of: store.projects)
    }

    @Test func putsPinnedProjectsBetweenRunningAndTheRest() async throws {
        try write(["dev": Self.listen()])
        let folders = ["alpha", "beta", "gamma"].map { root.appending(path: $0, directoryHint: .isDirectory) }
        for folder in folders { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        store.add(folders)
        await monitor.look()
        for project in store.projects where project.name != "alpha" { store.setPinned(true, for: project) }

        func names(_ kind: ProjectGroup) -> [String]? {
            groups().first { $0.kind == kind }?.projects.map(\.name)
        }
        #expect(groups().map(\.kind) == [.pinned, .idle])
        #expect(names(.pinned) == ["beta", "gamma", project.name])
        #expect(names(.idle) == ["alpha"])

        // Running goes first, pinned or not, and the pin is still there once it stops.
        let run = try startApproved()
        #expect(groups().map(\.kind) == [.running, .pinned, .idle])
        #expect(names(.running) == [project.name])
        await runner.stop(run)
        try await waitUntil { names(.pinned) == ["beta", "gamma", project.name] }

        for project in store.projects { store.setPinned(false, for: project) }
        #expect(groups().map(\.kind) == [.idle])
    }

    @Test func groupsByGitStatusWithWhatNeedsAttentionFirst() async throws {
        try write(["dev": Self.listen(), "dev:bad": "exit 3"])
        let folders = ["alpha", "beta", "gamma"].map { root.appending(path: $0, directoryHint: .isDirectory) }
        for folder in folders { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        store.add(folders)
        await monitor.look()
        var changed = GitStatus()
        changed.changes = 2
        // Its name sorts last, so only a running server puts it first under its heading.
        let states: [String: GitState] = ["alpha": .status(changed), "beta": .notGit, project.name: .status(changed)]
        func names() -> [[String]] { groups(by: .gitStatus, states).map { $0.projects.map(\.name) } }

        #expect(groups(by: .gitStatus, states).map(\.kind) == [.changes, .notGit, .reading])
        #expect(names() == [["alpha", project.name], ["beta"], ["gamma"]])

        let run = try startApproved("dev")
        #expect(names() == [[project.name, "alpha"], ["beta"], ["gamma"]])
        store.setPinned(true, for: store.projects.first { $0.name == "beta" }!)
        #expect(groups(by: .gitStatus, states).map(\.kind) == [.pinned, .changes, .reading])

        await runner.stop(run)
        let failed = try startApproved("dev:bad")
        try await waitUntil { failed.hasEnded && self.runner.group(of: self.project) == .closed }
        #expect(groups(by: .gitStatus, states).map(\.kind) == [.closed, .pinned, .changes, .reading])

        // Before everything is read, there's one heading, so nothing moves from one to another.
        let early = runner.arrangement(of: store.projects, by: .gitStatus, isReady: false) { states[$0.name] }
        #expect(!early.isSettled)
        #expect(early.groups(of: store.projects).map(\.kind) == [.reading])
    }

    @Test func groupsByWatchedFolder() async throws {
        try write(["dev": Self.listen(), "dev:bad": "exit 3"])
        // Two have the same name apart from a capital letter, and one is inside another.
        for path in ["a/work/zeta/.git", "a/work/eta/.git", "b/Work/theta/.git", "a/work/clients/iota/.git"] {
            try FileManager.default.createDirectory(at: root.appending(path: path), withIntermediateDirectories: true)
        }
        func folder(_ path: String) throws -> ParentFolder {
            try #require(store.parentFolders.first { $0.path.hasSuffix(path) })
        }
        for path in ["a/work", "b/Work", "a/work/clients"] { await store.addParentFolder(root.appending(path: path)) }
        // Added by itself too, but its folder is what counts.
        store.add([root.appending(path: "a/work/eta")])
        await monitor.look()
        let clients = try folder("/clients"), first = try folder("a/work"), second = try folder("b/Work")
        func names() -> [[String]] { groups(by: .folder).map { $0.projects.map(\.name) } }

        #expect(groups(by: .folder).map(\.kind) == [.folder(first), .folder(second), .folder(clients), .unwatched])
        #expect(names() == [["eta", "zeta"], ["theta"], ["iota"], [project.name]])
        #expect(store.title(of: clients) == "clients")
        #expect(store.title(of: first) == first.displayPath && store.title(of: second) == second.displayPath)

        store.setPinned(true, for: store.projects.first { $0.name == "iota" }!)
        let failed = try startApproved("dev:bad")
        try await waitUntil { failed.hasEnded && self.runner.group(of: self.project) == .closed }
        #expect(groups(by: .folder).map(\.kind) == [.closed, .pinned, .folder(first), .folder(second)])

        await store.removeParentFolder(second)
        #expect(store.title(of: first) == "work")
        await store.removeParentFolder(first)
        #expect(groups(by: .folder).map(\.kind) == [.closed, .pinned, .unwatched])
        #expect(names().last == ["eta"])
    }

    @Test func runningProjectsComeFirstInTheirFolder() async throws {
        try write(["dev": Self.listen()])
        let alpha = root.appending(path: "alpha", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: alpha, withIntermediateDirectories: true)
        store.add([alpha])
        await monitor.look()
        #expect(groups(by: .folder).map { $0.projects.map(\.name) } == [["alpha", project.name]])
        _ = try startApproved()
        #expect(groups(by: .folder).map { $0.projects.map(\.name) } == [[project.name, "alpha"]])
    }

    @Test func showsAProjectsOnlyServerOnceWhenItRunsOutside() async throws {
        try write(["dev": Self.listen()])
        _ = try startOutside("require('net').createServer().listen(0,'127.0.0.1')")
        try await waitUntil { !monitor.servers(in: project).isEmpty }
        #expect(runner.items(in: project).map(\.name) == ["node"])
        #expect(runner.group(of: project) == .running)
    }

    /// The rows' names, with how many servers each running one has.
    private var rows: [String] {
        runner.items(in: project).map { item in
            switch item {
            case .outside(let run): "\(run.name) \(run.servers.count)"
            case .choice(let commands): "Start: " + commands.map(\.name).joined(separator: ", ")
            case .ready, .run: item.name
            }
        }
    }

    @Test func namesAnOutsideServerAfterItsScript() async throws {
        try write(["dev:api": Self.listen(), "dev:site": Self.listen()])
        _ = try startOutside("npm", "run", "dev:api")
        try await waitUntil { !monitor.servers(in: project).isEmpty }
        #expect(rows == ["dev:api 1", "dev:site"])

        // One that no script started, so either script could be the one that's running.
        _ = try startOutside("require('net').createServer().listen(0,'127.0.0.1')")
        try await waitUntil { monitor.servers(in: project).count == 2 }
        #expect(rows == ["dev:api 1", "node 1", "Start: dev:site"])
    }

    @Test func showsAScriptWithSeveralServersOnceAndStopsThemAll() async throws {
        try write([
            "dev": "npm run dev:api & npm run dev:site & wait",
            "dev:api": Self.listen(), "dev:site": Self.listen(),
        ])
        let script = try startOutside("npm", "run", "dev")
        let other = try startOutside("require('net').createServer().listen(0,'127.0.0.1')")
        try await waitUntil { monitor.servers(in: project).count == 3 }
        #expect(rows == ["dev 2", "node 1", "Start: dev:api, dev:site"])

        let run = try #require(runner.outsideRuns(in: project).first { $0.isScript })
        #expect(run.id.pid == script.processIdentifier)
        #expect(await runner.stopOutside(run, in: project) == .stopped)
        #expect(!script.isRunning)
        #expect(other.isRunning)
        #expect(monitor.servers(in: project).map(\.id.pid) == [other.processIdentifier])
        #expect(await runner.stopOutside(run, in: project) == .changed)
    }

    @Test func doesNotNameAServerAfterTheWrongFoldersScript() async throws {
        try write(["dev": Self.listen()], extra: ["name": "root", "workspaces": ["web"]])
        try write(["dev": Self.listen()], extra: ["name": "web"], in: "web")
        // npm shows up as "npm run dev" in the project's folder, but this is the script in "web".
        _ = try startOutside("npm", "run", "dev", "-w", "web")
        try await waitUntil { !monitor.servers(in: project).isEmpty }
        #expect(rows == ["node 1", "Start: dev, web"])
    }

    @Test func showsAllServersThatOneCommandStarts() async throws {
        try write(["dev": Self.listen(then: "require('net').createServer().listen(0,'127.0.0.1')") + " & " + Self.listen()])
        let run = try startApproved()
        try await waitUntil { runner.servers(in: run).flatMap(\.addresses).count == 3 }
        await runner.stop(run)
        #expect(RunningProcess.family(of: run.members, session: run.root).isEmpty)
    }

    @Test func asksBeforeTheFirstStartAndWhenTheScriptChanges() async throws {
        try write(["dev": "exit 0"])
        let first = try #require(command)
        #expect(runner.start(first.id, in: project) == .needsApproval(first))
        #expect(runner.runs(in: project).first == nil)

        // The script changes while the question is open, so the yes doesn't count.
        try write(["dev": "exit 1"])
        let second = try #require(command)
        #expect(runner.start(first.id, in: project, approving: first) == .needsApproval(second))
        #expect(runner.runs(in: project).first == nil)

        #expect(runner.start(first.id, in: project, approving: second) == .started)
        try await waitUntil { runner.runs(in: project).first?.hasEnded == true }
        // Approved now, so another runner with the same settings doesn't ask.
        #expect(ServerRunner(monitor: monitor, defaults: defaults).start(first.id, in: project) == .started)
        try write(["dev": "exit 2"])
        guard case .needsApproval = runner.start(first.id, in: project) else { Issue.record("Started a changed command"); return }
    }

    @Test func startsAServerAndStopsEverythingItStarted() async throws {
        // The second program leaves the session, the way some tools put a part of themselves in the background.
        try write(["dev": Self.listen(then: "require('child_process').spawn('sleep',['600'],{detached:true})")])
        let run = try startApproved()
        try await waitUntil { !runner.servers(in: run).isEmpty && run.members.count >= 3 && run.output.contains("ready") }
        #expect(runner.outsideServers(in: project).isEmpty)
        let members = run.members
        #expect(members.contains { RunningProcess.arguments(of: $0.pid) == ["sleep", "600"] })

        await runner.stop(run)
        #expect(members.allSatisfy { RunningProcess.info(of: $0.pid)?.id != $0 })
        try await waitUntil { runner.runs(in: project).first == nil }
        #expect(monitor.servers(in: project).isEmpty)
    }

    @Test func endsAServerThatIgnoresBeingAsked() async throws {
        try write(["dev": Self.listen(then: "process.on('SIGTERM',()=>{})")])
        let run = try startApproved()
        try await waitUntil { !runner.servers(in: run).isEmpty }
        await runner.stopAll()
        #expect(RunningProcess.family(of: run.members, session: run.root).isEmpty)
    }

    /// Prints without a pause, notes how much of it went through, and closes when its input does.
    private static let chatty = "node chatty.js"

    private func writeChattyServer() throws {
        try write(["dev": Self.chatty])
        try Data("""
            const fs = require('fs'), line = 'x'.repeat(1023) + '\\n'
            let printed = 0
            const print = () => process.stdout.write(line, () => { fs.writeFileSync('printed', String(++printed)); setTimeout(print, 1) })
            process.stdin.on('end', () => process.exit(5)).resume()
            require('net').createServer().listen(0, '127.0.0.1', print)
            """.utf8).write(to: project.folder.appending(path: "chatty.js"))
    }

    private var printed: Int {
        (try? String(contentsOf: project.folder.appending(path: "printed"), encoding: .utf8)).flatMap(Int.init) ?? 0
    }

    @Test func aServerGoesOnPrintingAfterWyskrQuits() async throws {
        try writeChattyServer()
        let run = try startApproved()
        try await waitUntil { !runner.servers(in: run).isEmpty && printed > 0 }
        await runner.quit(stoppingServers: false)
        // More than macOS holds for a server that nobody reads.
        let before = printed
        try await waitUntil { printed > before + 200 }

        // The next Wyskr shows it as its own, without its output, and stops it without asking.
        let next = ServerRunner(monitor: monitor, defaults: defaults)
        var events = 0
        next.onEvent = { _, _ in events += 1 }
        let found = try #require(next.run(of: run.command.id))
        #expect(found.isFromBefore && found.state == .running && found.output.isEmpty)
        try await waitUntil { !next.servers(in: found).isEmpty }
        #expect(next.outsideServers(in: project).isEmpty)
        #expect(next.items(in: project).map(\.name) == ["dev"])
        #expect(next.start(run.command.id, in: project) == .started)
        #expect(next.run(of: run.command.id) === found)

        // It can be left running again, and stopped by the one after that.
        await next.quit(stoppingServers: false)
        let middle = printed
        try await waitUntil { printed > middle + 20 }
        let last = ServerRunner(monitor: monitor, defaults: defaults)
        let again = try #require(last.run(of: run.command.id))
        await last.stop(again)
        #expect(again.members.allSatisfy { RunningProcess.info(of: $0.pid)?.id != $0 })
        try await waitUntil { last.run(of: run.command.id) == nil && monitor.servers(in: project).isEmpty }
        #expect(events == 0)
        #expect(ServerRunner(monitor: monitor, defaults: defaults).runs(in: project).isEmpty)
    }

    @Test func quittingStopsServersWhenAskedTo() async throws {
        try write(["dev": Self.listen()])
        let run = try startApproved()
        try await waitUntil { !runner.servers(in: run).isEmpty }
        await runner.quit(stoppingServers: false)
        let next = ServerRunner(monitor: monitor, defaults: defaults)
        #expect(next.runs(in: project).count == 1)
        // Also one that was left running before.
        await next.quit(stoppingServers: true)
        #expect(RunningProcess.family(of: run.members).isEmpty)
        #expect(ServerRunner(monitor: monitor, defaults: defaults).runs(in: project).isEmpty)
    }

    @Test func nothingIsLeftBehindOnceALeftServerCloses() async throws {
        try write(["dev": Self.listen()])
        let run = try startApproved()
        try await waitUntil { !runner.servers(in: run).isEmpty }
        func drains() -> Set<DevServer.ID> {
            Set(RunningProcess.allIDs().compactMap(RunningProcess.info(of:)).filter {
                $0.parent == getpid() && RunningProcess.path(of: $0.id.pid) == "/bin/cat"
            }.map(\.id))
        }
        let before = drains()
        await runner.quit(stoppingServers: false)
        let new = drains().subtracting(before)
        #expect(!new.isEmpty)
        let next = ServerRunner(monitor: monitor, defaults: defaults)
        var crashed = false
        next.onEvent = { event, _ in if event == .crashed { crashed = true } }
        for server in run.members { RunningProcess.signal(server, SIGKILL) }
        // It goes away without a word, because nobody knows why it closed.
        try await waitUntil { next.runs(in: project).isEmpty && new.isDisjoint(with: drains()) }
        #expect(!crashed)
    }

    @Test func doesNotTakeAnotherProgramForOneItLeftRunning() async throws {
        try write(["dev": Self.listen()])
        let other = try startOutside("require('net').createServer().listen(0,'127.0.0.1')")
        try await waitUntil { !monitor.servers(in: project).isEmpty }
        // The same number as a server from before, but a program that started at another time.
        let left = ServerRun.Left(
            project: project.path, command: try #require(command), root: other.processIdentifier,
            members: [.init(pid: other.processIdentifier, started: 1)])
        defaults.set(try JSONEncoder().encode([left]), forKey: ServerRunner.leftRunningKey)
        let next = ServerRunner(monitor: monitor, defaults: defaults)
        #expect(next.runs(in: project).isEmpty)
        #expect(next.outsideServers(in: project).count == 1)
        await next.quit(stoppingServers: true)
        #expect(other.isRunning)
    }

    @Test func saysWhyAServerDidNotStart() async throws {
        try write(["dev": "echo 'Port 3000 is taken' >&2; exit 3"])
        let run = try startApproved()
        try await waitUntil { run.hasEnded }
        #expect(run.state == .ended(code: 3))
        #expect(run.output.contains("Port 3000 is taken"))
        runner.dismiss(run)
        #expect(runner.runs(in: project).first == nil)
    }

    @Test func onlySaysThatAServerCrashedWhenItDid() async throws {
        try write(["dev:bad": "exit 3", "dev:done": "exit 0", "dev:asked": Self.listen(), "dev:killed": Self.listen(),
                   "dev:stopped": Self.listen(), "dev:rude": Self.listen(then: "process.on('SIGTERM',()=>process.exit(1))"),
                   "dev:quit": Self.listen(then: "process.on('SIGTERM',()=>process.exit(1))")])
        var crashed: [String] = []
        runner.onEvent = { if $0 == .crashed { crashed.append($1.command.name) } }

        let bad = try startApproved("dev:bad"), done = try startApproved("dev:done")
        let asked = try startApproved("dev:asked"), killed = try startApproved("dev:killed")
        let stopped = try startApproved("dev:stopped"), rude = try startApproved("dev:rude"), quit = try startApproved("dev:quit")
        try await waitUntil { bad.hasEnded && done.hasEnded && [asked, killed, stopped, rude, quit].allSatisfy { !self.runner.servers(in: $0).isEmpty } }

        // The way another program would close them, first asking and then by force.
        for server in runner.servers(in: asked) { kill(server.id.pid, SIGTERM) }
        for server in runner.servers(in: killed) { kill(server.id.pid, SIGKILL) }
        try await waitUntil { asked.hasEnded && killed.hasEnded }

        // From Wyskr, also when the server answers with an error.
        await runner.stop(stopped)
        await runner.stop(rude)
        await runner.stopAll()
        try await waitUntil { [stopped, rude, quit].allSatisfy { self.runner.run(of: $0.command.id) == nil } }
        #expect(crashed.sorted() == ["dev:bad", "dev:killed"], "\(asked.state)")
    }

    @Test func stopsAnOutsideServerAndLeavesOthersAlone() async throws {
        let server = try startOutside("require('net').createServer().listen(0,'127.0.0.1')")
        let other = try startOutside("require('net').createServer().listen(0,'127.0.0.1')")
        try await waitUntil { runner.outsideServers(in: project).count == 2 }
        let shown = try #require(runner.outsideRuns(in: project).first { $0.id.pid == server.processIdentifier })

        #expect(await runner.stopOutside(shown, in: project) == .stopped)
        #expect(!server.isRunning)
        #expect(other.isRunning)
        #expect(await runner.stopOutside(shown, in: project) == .changed)
        #expect(other.isRunning)
    }

    @Test func stopsSeveralServersAndSaysWhatIsLeft() async throws {
        try write(["dev": Self.listen()])
        let run = try startApproved()
        let polite = try startOutside("require('net').createServer().listen(0,'127.0.0.1')")
        let stubborn = try startOutside("process.on('SIGTERM',()=>{});require('net').createServer().listen(0,'127.0.0.1')")
        try await waitUntil { !runner.servers(in: run).isEmpty && runner.outsideRuns(in: project).count == 2 }
        let shown = runner.serversToStop(in: store.projects)
        #expect(shown.count == 3)
        #expect(shown.own.map(\.command) == [run.command])

        // Started after the question, so the person's yes doesn't cover it.
        let later = try startOutside("require('net').createServer().listen(0,'127.0.0.1')")
        try await waitUntil { runner.outsideRuns(in: project).count == 3 }

        let left = await runner.stop(shown)
        #expect(left.map(\.server.id.pid) == [stubborn.processIdentifier])
        #expect(left.map(\.result) == [.stillRunning])
        #expect(!polite.isRunning)
        #expect(stubborn.isRunning)
        #expect(later.isRunning)
        try await waitUntil { runner.run(of: run.command.id) == nil }
        kill(stubborn.processIdentifier, SIGKILL)
    }

    @Test func neverForcesAnOutsideServer() async throws {
        let server = try startOutside("process.on('SIGTERM',()=>{});require('net').createServer().listen(0,'127.0.0.1')")
        try await waitUntil { !runner.outsideServers(in: project).isEmpty }
        let shown = try #require(runner.outsideRuns(in: project).first)
        #expect(await runner.stopOutside(shown, in: project) == .stillRunning)
        #expect(server.isRunning)
        kill(server.processIdentifier, SIGKILL)
    }

    @Test func leavesAProcessAloneWhenItsIDWasReused() async throws {
        let server = try startOutside("require('net').createServer().listen(0,'127.0.0.1')")
        try await waitUntil { !runner.outsideServers(in: project).isEmpty }
        RunningProcess.signal(.init(pid: server.processIdentifier, started: 1), SIGKILL)
        try await Task.sleep(for: .milliseconds(200))
        #expect(server.isRunning)
    }

    @Test func outputDropsColoursAndKeepsOnlyTheEnd() {
        let buffer = OutputBuffer()
        buffer.append(Data("\u{1B}[32mready\u{1B}[0m in 5 ms\r\n".utf8))
        #expect(buffer.text == "ready in 5 ms")
        buffer.append(Data(String(repeating: "x", count: 100_000).utf8))
        #expect(buffer.text.utf8.count == 64 * 1024)
    }

    @Test func outputReadsLikeATerminalWithoutItsCodes() {
        func text(_ parts: String...) -> String {
            let buffer = OutputBuffer()
            // Asked for after each part, because the text is kept until there's more.
            for part in parts {
                buffer.append(Data(part.utf8))
                _ = buffer.text
            }
            return buffer.text
        }
        #expect(text("one\r\ntwo\rthree\n\nfour\r\r\nfive") == "one\ntwo\nthree\n\nfour\n\nfive")
        #expect(text("one\r\u{1B}[0m\ntwo") == "one\ntwo")
        #expect(text("\u{1B}[1;38;5;12mé 🐈\u{1B}[0m \u{1B}[2K\u{1B}[?25hok") == "é 🐈 ok")
        #expect(text("\u{1B}]0;title\u{07}a\u{1B}]8;;http://x\u{1B}\\link\u{1B}]8;;\u{1B}\\") == "alink")
        #expect(text("\u{1B}Ma\u{1B}7b\u{1B}[é c\u{1B}]never ends") == "a\u{1B}7b\u{1B}[é c\u{1B}]never ends")
        // A code that arrives in two parts.
        #expect(text("a\u{1B}[3", "2mb") == "ab")
    }

    @Test func findsCommandsAgainOnlyWhenSomethingChanged() throws {
        let found = FoundCommands()
        func names() -> [String]? { found.commands(in: [project])[project.id]?.map(\.name) }
        #expect(names() == [])
        try write(["dev": "one"])
        #expect(names() == ["dev"])
        try write(["dev": "one", "dev:api": "two"])
        #expect(names() == ["dev", "dev:api"])
        let inner = project.folder.appending(path: "apps/web", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        #expect(names() == ["dev", "dev:api"])
        let package = inner.appending(path: "package.json")
        try Data(#"{"scripts":{"dev":"a"}}"#.utf8).write(to: package)
        #expect(names() == ["dev", "dev:api", "apps/web"])
        // Written in place, which leaves the folder as it was.
        let file = try FileHandle(forWritingTo: package)
        try file.write(contentsOf: Data(#"{"scripts":{"xyz":"a"}}"#.utf8))
        try file.close()
        #expect(names() == ["dev", "dev:api"])
        #expect(found.commands(in: [project])[project.id] == StartCommand.all(in: project))
        try Data().write(to: project.folder.appending(path: "pnpm-lock.yaml"))
        #expect(found.commands(in: [project])[project.id]?.first?.line == "pnpm run dev")
        try FileManager.default.removeItem(at: project.folder.appending(path: "package.json"))
        #expect(names() == [])
    }
}
