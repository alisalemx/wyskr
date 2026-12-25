import Darwin

/// A process with at least one open TCP port, as macOS describes it.
struct Listener {
    struct Socket {
        /// The same for every process that shares the socket, like a server and the workers it starts.
        let handle: UInt64
        let address: ServerAddress

        /// A port macOS picked at random, or one that Node and Wrangler open for a debugger.
        var isHelper: Bool { address.port >= 49152 || (9229...9239).contains(address.port) }
    }

    let id: DevServer.ID
    let parent: Int32
    let group: UInt32
    let program: String
    let folder: String
    let sockets: [Socket]
}

extension Listener {
    /// The listening processes whose folder passes the check. macOS only describes the person's own processes, so others are skipped.
    static func all(where isIncluded: (String) -> Bool) -> [Listener] {
        processIDs().compactMap { pid in
            // Checking the folder first keeps this fast, because few processes run inside a project.
            guard let folder = folder(of: pid), isIncluded(folder) else { return nil }
            let sockets = sockets(of: pid)
            guard !sockets.isEmpty, let info = info(of: pid) else { return nil }
            return Listener(
                id: .init(pid: pid, started: info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec),
                parent: Int32(bitPattern: info.pbi_ppid),
                group: info.pbi_pgid,
                program: program(of: pid) ?? "Unknown program",
                folder: folder,
                sockets: sockets
            )
        }
    }

    private static func processIDs() -> [pid_t] {
        // Room for programs that start between the two calls.
        var pids = [pid_t](repeating: 0, count: Int(max(proc_listallpids(nil, 0), 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        return pids.prefix(Int(max(count, 0))).filter { $0 > 0 }
    }

    private static func info(of pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
    }

    private static func folder(of pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: &info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return path.isEmpty ? nil : path
    }

    private static func program(of pid: pid_t) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(decoding: buffer.prefix(Int(length)), as: UTF8.self).split(separator: "/").last.map(String.init)
    }

    private static func sockets(of pid: pid_t) -> [Socket] {
        let stride = MemoryLayout<proc_fdinfo>.stride
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0 else { return [] }
        var files = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / stride + 16)
        let filled = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &files, Int32(files.count * stride))
        return files.prefix(Int(max(filled, 0)) / stride)
            .filter { $0.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) }
            .compactMap { socket(pid, $0.proc_fd) }
    }

    private static func socket(_ pid: pid_t, _ file: Int32) -> Socket? {
        var info = socket_fdinfo()
        let size = Int32(MemoryLayout<socket_fdinfo>.size)
        guard proc_pidfdinfo(pid, file, PROC_PIDFDSOCKETINFO, &info, size) == size,
              info.psi.soi_kind == Int32(SOCKINFO_TCP),
              info.psi.soi_proto.pri_tcp.tcpsi_state == Int32(TSI_S_LISTEN)
        else { return nil }
        let tcp = info.psi.soi_proto.pri_tcp.tcpsi_ini
        return Socket(
            handle: info.psi.soi_so,
            address: ServerAddress(host: host(of: tcp), port: UInt16(truncatingIfNeeded: tcp.insi_lport).byteSwapped)
        )
    }

    /// "localhost" when the server answers there, and otherwise the one address it listens on.
    private static func host(of socket: in_sockinfo) -> String {
        var address = socket.insi_laddr
        var text = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        if socket.insi_vflag & UInt8(INI_IPV6) != 0 {
            inet_ntop(AF_INET6, &address.ina_6, &text, socklen_t(text.count))
        } else {
            inet_ntop(AF_INET, &address.ina_46.i46a_addr4, &text, socklen_t(text.count))
        }
        let host = String(decoding: text.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
        return ["0.0.0.0", "127.0.0.1", "::", "::1"].contains(host) ? "localhost" : host
    }
}
