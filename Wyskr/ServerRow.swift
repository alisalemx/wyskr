import SwiftUI
import WyskrCore

/// The round icon of a row, like the ones in the Mac's own Wi-Fi menu. It's filled while the server runs.
struct RoundIcon: View {
    let systemName: String
    var isOn = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .frame(width: 26, height: 26)
            .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .circle)
            .contentShape(.circle)
    }
}

/// The button that starts a server.
struct StartButton: View {
    let command: StartCommand
    let project: Project

    @Environment(ServerRunner.self) private var runner
    @Environment(\.ask) private var ask

    var body: some View {
        Button { ask.start(command.id, in: project, with: runner) } label: { RoundIcon(systemName: "play.fill") }
            .buttonStyle(.plain)
            .help("Start \(command.name)")
            .accessibilityLabel("Start \(command.name) in \(project.name)")
    }
}

/// One of a project's servers: a round button that starts or stops it, its name, and its address.
struct ServerRow: View {
    let item: ServerItem
    let project: Project
    /// Whether its output is already on screen beside it.
    var isShowingOutput = false
    let showOutput: (ServerRun) -> Void

    @Environment(ServerRunner.self) private var runner
    @Environment(\.ask) private var ask

    var body: some View {
        HStack(spacing: 8) {
            button
            Text(item.name)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(item.name)
            Spacer(minLength: 8)
            status.fixedSize()
        }
        .frame(minHeight: 26)
    }

    @ViewBuilder private var button: some View {
        switch item {
        case .ready(let command):
            StartButton(command: command, project: project)
        case .run(let run) where run.hasEnded:
            StartButton(command: run.command, project: project)
        case .run(let run):
            stopButton(disabled: run.state == .stopping) { Task { await runner.stop(run) } }
        case .outside(let server):
            stopButton(disabled: runner.isClosing(server)) { ask(.stop(server, project)) }
        }
    }

    private func stopButton(disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { RoundIcon(systemName: "stop.fill", isOn: true) }
            .buttonStyle(.plain)
            .disabled(disabled)
            .help("Stop \(item.name)")
            .accessibilityLabel("Stop \(item.name) in \(project.name)")
    }

    @ViewBuilder private var status: some View {
        switch item {
        case .ready:
            EmptyView()
        case .outside(let server):
            HStack(spacing: 8) {
                if runner.isClosing(server) { waiting("Stopping…") } else { ServerAddresses(servers: [server]) }
                // Only Wyskr's own servers have output, and the empty space keeps the addresses in line.
                outputButton {}.hidden()
            }
        case .run(let run):
            switch run.state {
            case .ended:
                if isShowingOutput {
                    ClosedLabel("Closed")
                } else {
                    Button { showOutput(run) } label: { ClosedLabel("Closed, see why") }.buttonStyle(.plain)
                }
            case .stopping:
                waiting("Stopping…")
            case .running:
                let servers = runner.servers(in: run)
                HStack(spacing: 8) {
                    if servers.isEmpty { waiting("Starting…") } else { ServerAddresses(servers: servers) }
                    outputButton { showOutput(run) }
                }
            }
        }
    }

    private func outputButton(action: @escaping () -> Void) -> some View {
        Button("Show output of \(item.name)", systemImage: "text.alignleft", action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Show output")
    }

    private func waiting(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary)
    }
}

/// Says that a server closed by itself. Only the icon is red, because red text is hard to read on the panel.
struct ClosedLabel: View {
    let text: String

    /// Increased on a selected row that's filled with the accent colour, where red is hard to see.
    @Environment(\.backgroundProminence) private var backgroundProminence

    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(backgroundProminence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(.red))
            Text(text)
        }
    }
}

/// The servers' addresses, each a link that opens in the browser.
private struct ServerAddresses: View {
    let servers: [DevServer]

    var body: some View {
        VStack(alignment: .trailing) {
            ForEach(servers) { server in
                ForEach(server.addresses, id: \.self) { address in
                    if let url = address.url {
                        Link(address.text, destination: url)
                            // The Mac's own link colour, because the accent colour is too dark to read as text in dark mode.
                            .foregroundStyle(Color(nsColor: .linkColor))
                            .help("\(server.program) in \((server.folder as NSString).abbreviatingWithTildeInPath)")
                    }
                }
            }
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}
