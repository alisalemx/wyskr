import SwiftUI
import WyskrCore

/// Every server a project has, one per line, with the buttons to start and stop it.
struct ServerControls: View {
    let project: Project

    @Environment(ServerMonitor.self) private var monitor
    @Environment(ServerRunner.self) private var runner
    @Environment(\.askAboutServer) private var ask

    var body: some View {
        let outside = runner.outsideServers(in: project)
        let runs = runner.runs(in: project)
        VStack(alignment: .leading) {
            ForEach(runs, id: \.command.id) { run in
                RunLine(run: run)
            }
            ForEach(outside) { server in
                ServerLine(name: server.program) {
                    ServerAddresses(server: server)
                    Button("Stop \(server.program)", systemImage: "stop.fill") { ask(.stop(server, project)) }
                        .disabled(runner.isClosing(server))
                        .help("Stop \(server.program)")
                }
            }
            ForEach(startable(outside: outside, runs: runs)) { command in
                ServerLine(name: command.name) {
                    StartButton(command: command, project: project)
                }
            }
        }
        .font(.callout)
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    /// Leaves out a project's only server when one from outside Wyskr is already running, because it's most likely the same one.
    private func startable(outside: [DevServer], runs: [ServerRun]) -> [StartCommand] {
        let commands = monitor.commands(in: project)
        if commands.count == 1, !outside.isEmpty { return [] }
        let shown = Set(runs.map(\.command.id))
        return commands.filter { !shown.contains($0.id) }
    }
}

private struct ServerLine<Controls: View>: View {
    let name: String
    @ViewBuilder let controls: Controls

    var body: some View {
        HStack {
            Text(name)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(name)
            Spacer()
            controls.fixedSize()
        }
    }
}

private struct StartButton: View {
    let command: StartCommand
    let project: Project

    @Environment(ServerRunner.self) private var runner
    @Environment(\.askAboutServer) private var ask

    var body: some View {
        Button("Start \(command.name)", systemImage: "play.fill") { ask.start(command.id, in: project, with: runner) }
            .help("Start \(command.name)")
    }
}

/// A server that Wyskr started.
private struct RunLine: View {
    let run: ServerRun

    @Environment(ServerRunner.self) private var runner
    @Environment(\.askAboutServer) private var ask

    var body: some View {
        let servers = runner.servers(in: run)
        ServerLine(name: run.command.name) {
            switch run.state {
            case .ended:
                Button("Closed, see why") { ask(.output(run)) }
                    .labelStyle(.titleOnly)
                StartButton(command: run.command, project: run.project)
            case .stopping:
                Text("Stopping…").foregroundStyle(.secondary)
            case .running:
                if servers.isEmpty {
                    Text("Starting…").foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .trailing) {
                        ForEach(servers) { ServerAddresses(server: $0) }
                    }
                }
                Button("Show output of \(run.command.name)", systemImage: "text.alignleft") { ask(.output(run)) }
                    .help("Show output")
                Button("Stop \(run.command.name)", systemImage: "stop.fill") { Task { await runner.stop(run) } }
                    .help("Stop \(run.command.name)")
            }
        }
    }
}
