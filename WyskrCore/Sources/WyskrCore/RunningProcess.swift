import Darwin

/// Reads and signals processes. A process is always named by its ID and start time together, because macOS reuses the IDs.
enum RunningProcess {
    struct Info {
        let id: DevServer.ID
        let parent: Int32
        let group: UInt32
    }

    static func allIDs() -> [pid_t] {
        // Room for programs that start between the two calls.
        var pids = [pid_t](repeating: 0, count: Int(max(proc_listallpids(nil, 0), 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        return pids.prefix(Int(max(count, 0))).filter { $0 > 0 }
    }

    /// Nothing for a process that ended or belongs to someone else.
    static func info(of pid: pid_t) -> Info? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.pbi_status != UInt32(SZOMB) else { return nil }
        return Info(
            id: .init(pid: pid, started: info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec),
            parent: Int32(bitPattern: info.pbi_ppid),
            group: info.pbi_pgid
        )
    }

    /// Where the program's file is.
    static func path(of pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : nil
    }

    /// The words the program was started with. The same buffer holds its environment, which can contain secrets and is never read.
    static func arguments(of pid: pid_t) -> [String] {
        var name = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&name, 3, nil, &size, nil, 0) == 0, size > 4 else { return [] }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&name, 3, &buffer, &size, nil, 0) == 0, size > 4 else { return [] }
        let count = Int(buffer.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        // The program's path comes first, then empty padding, then the arguments.
        let rest = buffer[4..<size].drop { $0 != 0 }.drop { $0 == 0 }
        return rest.split(separator: 0, maxSplits: count, omittingEmptySubsequences: false)
            .prefix(count).map { String(decoding: $0, as: UTF8.self) }
    }

    /// The given processes that are still running, everything they started, and everything in the session.
    static func family(of roots: Set<DevServer.ID>, session: pid_t? = nil) -> Set<DevServer.ID> {
        let all = allIDs().compactMap(info(of:))
        let children = Dictionary(grouping: all, by: \.parent)
        var family: Set<DevServer.ID> = []
        var next = all.filter { roots.contains($0.id) || (session != nil && getsid($0.id.pid) == session) }
        while let process = next.popLast() {
            guard process.id.pid > 1, process.id.pid != getpid(), family.insert(process.id).inserted else { continue }
            next += children[process.id.pid] ?? []
        }
        return family
    }

    /// Checks that it's still the same process right before signalling it.
    static func signal(_ id: DevServer.ID, _ signal: Int32) {
        guard id.pid > 1, id.pid != getpid(), info(of: id.pid)?.id == id else { return }
        kill(id.pid, signal)
    }

    /// Asks the processes and everything they started to close, and waits up to `patience` for that.
    /// With `force`, it then ends whatever is left. Returns whether they all closed.
    static func stop(
        _ roots: Set<DevServer.ID>, session: pid_t? = nil, force: Bool, patience: Duration = .seconds(5)
    ) async -> Bool {
        var known = roots
        var asked: Set<DevServer.ID> = []
        let start = ContinuousClock.now
        while true {
            let running = family(of: known, session: session)
            if running.isEmpty { return true }
            known.formUnion(running)
            let waited = start.duration(to: .now)
            if waited > patience {
                guard force, waited < patience + .seconds(2) else { return false }
                for id in running { signal(id, SIGKILL) }
            } else {
                for id in running.subtracting(asked) { signal(id, SIGTERM) }
                asked.formUnion(running)
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}
