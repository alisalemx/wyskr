import Foundation
import Observation

/// Starts and stops servers, and only when the person asks. docs/SECURITY.md has the rules it follows.
@MainActor
@Observable
public final class ServerRunner {
    static let approvalsKey = "approvedCommands"
    static let leftRunningKey = "leftRunning"

    public enum StartResult: Hashable, Sendable {
        case started
        /// Nothing ran. The person has to approve this command first.
        case needsApproval(StartCommand)
        case failed(String)
    }

    public enum StopResult: Hashable, Sendable {
        case stopped
        /// It closed, or it's no longer the program the person was asked about, so nothing was stopped.
        case changed
        case stillRunning
    }

    /// What happens to a server that Wyskr started.
    public enum Event: Sendable {
        case started
        /// It closed because something went wrong, and not because anyone asked it to.
        case crashed
        /// The person cleared what was left of one that had closed.
        case cleared
    }

    /// Hears about every event right after it happened.
    @ObservationIgnored public var onEvent: ((Event, ServerRun) -> Void)?

    private var runs: [StartCommand.ID: ServerRun] = [:]
    /// Servers from outside Wyskr that are closing right now.
    private var closing: Set<DevServer.ID> = []

    @ObservationIgnored let monitor: ServerMonitor
    @ObservationIgnored private let defaults: UserDefaults

    public init(monitor: ServerMonitor, defaults: UserDefaults = .standard) {
        self.monitor = monitor
        self.defaults = defaults
        // Wyskr started these, so they're its own again, and stopping one doesn't ask first.
        let left = defaults.data(forKey: Self.leftRunningKey).flatMap { try? JSONDecoder().decode([ServerRun.Left].self, from: $0) }
        for run in (left ?? []).compactMap(ServerRun.init) {
            runs[run.command.id] = run
            Task { await watch(run) }
        }
    }

    public func run(of command: StartCommand.ID) -> ServerRun? {
        runs[command]
    }

    /// Everything Wyskr started in the project, including a server whose script is gone since.
    public func runs(in project: Project) -> [ServerRun] {
        runs.values.filter { $0.project == project }
            .sorted { ($0.command.id.folder, $0.command.id.script) < ($1.command.id.folder, $1.command.id.script) }
    }

    /// The project's servers that Wyskr didn't start.
    public func outsideServers(in project: Project) -> [DevServer] {
        let own = runs(in: project).reduce(into: Set()) { $0.formUnion($1.members) }
        return monitor.servers(in: project).filter { !own.contains($0.id) }
    }

    /// The same servers as rows, with the ones that one script started together.
    public func outsideRuns(in project: Project) -> [OutsideRun] {
        var runs: [OutsideRun] = []
        for server in outsideServers(in: project) {
            if let script = server.script, let index = runs.firstIndex(where: { $0.script == script }) {
                runs[index].servers.append(server)
            } else {
                runs.append(OutsideRun(script: server.script, servers: [server]))
            }
        }
        return runs
    }

    /// The servers in a run, which can be several when one command starts them together.
    public func servers(in run: ServerRun) -> [DevServer] {
        monitor.servers(in: run.project).filter { run.members.contains($0.id) }
    }

    public func isClosing(_ run: OutsideRun) -> Bool {
        run.servers.contains { closing.contains($0.id) }
    }

    // MARK: Starting

    /// Starts one of the project's servers if its command is approved. `approving` is the command the person just said yes to.
    public func start(_ id: StartCommand.ID, in project: Project, approving approved: StartCommand? = nil) -> StartResult {
        if let run = runs[id], !run.hasEnded { return .started }
        // Read again every time, so what runs is what was approved.
        guard let command = monitor.currentCommands(in: project).first(where: { $0.id == id }) else {
            return .failed("“\(id.script)” is no longer one of the project’s scripts or its start command.")
        }
        if command == approved {
            save(command)
        } else if command != approval(for: id) {
            return .needsApproval(command)
        }
        do {
            let run = try ServerRun(project: project, command: command)
            runs[id] = run
            Task { await watch(run) }
            onEvent?(.started, run)
            return .started
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    private func approval(for id: StartCommand.ID) -> StartCommand? {
        (defaults.dictionary(forKey: Self.approvalsKey)?[Self.key(id)] as? Data)
            .flatMap { try? JSONDecoder().decode(StartCommand.self, from: $0) }
    }

    /// A typed line can have spaces, so two keys could match. Then Wyskr only asks again, because the whole command has to.
    private static func key(_ id: StartCommand.ID) -> String { "\(id.script) \(id.folder)" }

    private func save(_ command: StartCommand) {
        var approvals = defaults.dictionary(forKey: Self.approvalsKey) ?? [:]
        approvals[Self.key(command.id)] = try? JSONEncoder().encode(command)
        defaults.set(approvals, forKey: Self.approvalsKey)
    }

    /// Follows a run until everything in it has closed.
    private func watch(_ run: ServerRun) async {
        var code = run.check()
        while code == nil {
            if servers(in: run).isEmpty { await monitor.look() }
            try? await Task.sleep(for: .milliseconds(300))
            code = run.check()
        }
        // The last of the output can arrive just after the program closes.
        try? await Task.sleep(for: .milliseconds(100))
        _ = run.check()
        await monitor.look()
        // Nobody knows why one from before closed, so it only goes away, like one from outside.
        if run.state == .stopping || run.isFromBefore {
            runs[run.command.id] = nil
        } else {
            run.state = .ended(code: code ?? 0)
            if run.hasCrashed { onEvent?(.crashed, run) }
        }
    }

    // MARK: Stopping

    /// Stops the server that Wyskr started, with everything it started.
    public func stop(_ run: ServerRun) async {
        guard run.state == .running else { return }
        run.state = .stopping
        await run.stop()
    }

    /// Forgets a run that ended by itself, with its output.
    public func dismiss(_ run: ServerRun) {
        guard run.hasEnded, runs[run.command.id] === run else { return }
        runs[run.command.id] = nil
        onEvent?(.cleared, run)
    }

    /// Stops what was started outside Wyskr. Call it only after the person said yes to exactly this.
    public func stopOutside(_ run: OutsideRun, in project: Project) async -> StopResult {
        guard !isClosing(run) else { return .changed }
        let ids = Set(run.servers.map(\.id))
        closing.formUnion(ids)
        defer { closing.subtract(ids) }
        // The person may have taken a while to answer, so look again right before stopping it.
        await monitor.look()
        guard outsideRuns(in: project).contains(run) else { return .changed }
        // Never forced, because closing it suddenly could lose work.
        let stopped = await RunningProcess.stop([run.script?.id ?? Self.launcher(of: run.id, in: project)], force: false)
        await monitor.look()
        return stopped ? .stopped : .stillRunning
    }

    /// Tools like Wrangler run the server as a child and bring it back when it closes, so the tool has to close instead.
    /// Only goes up to a program from the project's own folder, so it never reaches a terminal, an editor, or an AI agent.
    static func launcher(of id: DevServer.ID, in project: Project) -> DevServer.ID {
        guard var current = RunningProcess.info(of: id.pid), current.id == id else { return id }
        while let parent = RunningProcess.info(of: current.parent), parent.group == current.group,
              RunningProcess.arguments(of: parent.id.pid).prefix(8).contains(where: { $0.hasPrefix(project.path + "/") }) {
            current = parent
        }
        return current.id
    }

    /// For quitting. Servers go on without Wyskr unless they should stop too. One that's already stopping still does, and so
    /// does one that can't go on by itself.
    public func quit(stoppingServers: Bool) async {
        var left: [ServerRun.Left] = []
        if !stoppingServers {
            for (id, run) in runs where run.state == .running {
                guard let server = run.leave() else { continue }
                left.append(server)
                runs[id] = nil
            }
        }
        defaults.set(try? JSONEncoder().encode(left), forKey: Self.leftRunningKey)
        await stopAll()
    }

    /// Stops everything that Wyskr started.
    public func stopAll() async {
        let active = runs.values.filter { !$0.hasEnded }
        await withTaskGroup { group in
            for run in active {
                group.addTask {
                    await MainActor.run { run.state = .stopping }
                    await run.stop()
                }
            }
        }
    }

    public var isRunningAny: Bool {
        runs.values.contains { !$0.hasEnded }
    }
}

extension ServerRun {
    public var hasEnded: Bool {
        if case .ended = state { true } else { false }
    }

    /// Whether it closed because something went wrong. One that finished without an error didn't crash, and neither did one
    /// that another program asked to close, like `kill` in a terminal. Those end with 128 and the number of the request.
    public var hasCrashed: Bool {
        guard case .ended(let code) = state else { return false }
        return ![0, 128 + SIGHUP, 128 + SIGINT, 128 + SIGTERM].contains(code)
    }
}
