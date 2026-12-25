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
        let commands = shownCommands(outside: outside, runs: runs)
        VStack(alignment: .leading) {
            // A server keeps its place when it starts or stops, so its line never moves away from the pointer.
            ForEach(commands) { command in
                if let run = runs.first(where: { $0.command.id == command.id }) {
                    RunLine(run: run)
                } else {
                    ServerLine(name: command.name) {
                        StartButton(command: command, project: project)
                    }
                }
            }
            // Still running, but no longer in the project's package.json.
            ForEach(runs.filter { run in !commands.contains { $0.id == run.command.id } }, id: \.command.id) { run in
                RunLine(run: run)
            }
            ForEach(outside) { server in
                ServerLine(name: server.program) {
                    if runner.isClosing(server) { Text("Stopping…").foregroundStyle(.secondary) }
                    ServerAddresses(server: server)
                    Button("Stop \(server.program)", systemImage: "stop.fill") { ask(.stop(server, project)) }
                        .disabled(runner.isClosing(server))
                        .help("Stop \(server.program)")
                }
            }
        }
        .font(.callout)
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    /// Leaves out a project's only server when one from outside Wyskr is already running, because it's most likely the same one.
    private func shownCommands(outside: [DevServer], runs: [ServerRun]) -> [StartCommand] {
        let commands = monitor.commands(in: project)
        return commands.count == 1 && runs.isEmpty && !outside.isEmpty ? [] : commands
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
