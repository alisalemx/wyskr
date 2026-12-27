import SwiftUI
import WyskrCore

/// The round icon of a row, like the ones in the Mac's own Wi-Fi menu. It's filled while the server runs.
struct RoundIcon: View {
    let systemName: String
    var isOn = false

    static let size: CGFloat = 26

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .frame(width: Self.size, height: Self.size)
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

/// One row for the scripts that aren't running, which opens a menu to pick one.
struct StartMenu: View {
    let commands: [StartCommand]
    let project: Project

    @Environment(ServerRunner.self) private var runner
    @Environment(\.ask) private var ask

    var body: some View {
        Menu {
            ForEach(commands) { command in
                Button(command.name) { ask.start(command.id, in: project, with: runner) }
            }
        } label: {
            HStack(spacing: 8) {
                RoundIcon(systemName: "play.fill")
                Text("Start…")
                // Tells it apart from a row that starts a server straight away.
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, -3)
            }
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(minHeight: 26)
        .help("Start another server")
        .accessibilityLabel("Start another server in \(project.name)")
    }
}

/// One of a project's servers: a round button that starts or stops it, its name, and its address.
struct ServerRow: View {
    let item: ServerItem
    let project: Project
    /// Whether its output is already on screen beside it.
    var isShowingOutput = false
    /// Whether a running server has a button for its output. One that closed always has a way to it.
    var hasOutputButton = true
    let showOutput: (ServerRun) -> Void

    @Environment(ServerRunner.self) private var runner
    @Environment(\.ask) private var ask

    var body: some View {
        if case .choice(let commands) = item {
            StartMenu(commands: commands, project: project)
        } else {
            row
        }
    }

    private var row: some View {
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
        case .outside(let run):
            stopButton(disabled: runner.isClosing(run)) { ask(.stop(run, project)) }
        case .choice:
            EmptyView()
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
        case .ready, .choice:
            EmptyView()
        case .outside(let run):
            if runner.isClosing(run) { waiting("Stopping…") } else { ServerAddresses(servers: run.servers) }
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
                    // Before the address, so every address ends at the row's edge. Only Wyskr's own servers have output.
                    if hasOutputButton { outputButton { showOutput(run) } }
                    if servers.isEmpty { waiting("Starting…") } else { ServerAddresses(servers: servers) }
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

/// Says that a project has a server running, with the accent colour that a running server's button has.
struct RunningLabel: View {
    /// Increased on a selected row that's filled with the accent colour.
    @Environment(\.backgroundProminence) private var backgroundProminence

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "circle.fill")
                // Only a dot, because a play sign would look like the button that starts a server.
                .font(.system(size: 7))
                .foregroundStyle(backgroundProminence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(.tint))
            Text("Running")
        }
    }
}

/// The servers' addresses, each a link that opens in the browser picked in Settings.
private struct ServerAddresses: View {
    let servers: [DevServer]

    @Environment(AppSettings.self) private var settings
    @Environment(\.browsers) private var browsers

    var body: some View {
        VStack(alignment: .trailing) {
            ForEach(servers) { server in
                ForEach(server.addresses, id: \.self) { address in
                    if let url = address.url {
                        Link(address.text, destination: url)
                            // Not the accent colour, which is made for buttons and too dark to read as text in dark mode.
                            .foregroundStyle(Color(.linkTeal))
                            .help("\(server.program) in \((server.folder as NSString).abbreviatingWithTildeInPath)")
                    }
                }
            }
        }
        // Only for these. Other links, like the one to a new version, open in the default browser.
        .environment(\.openURL, OpenURLAction { address in
            browsers.open(address, choice: settings.browser)
            return .handled
        })
        .monospacedDigit()
        .lineLimit(1)
    }
}
