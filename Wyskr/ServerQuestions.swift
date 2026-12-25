import SwiftUI
import WyskrCore

/// Something about a server that needs the whole panel or window for a moment.
enum ServerQuestion {
    case approve(StartCommand, Project)
    case stop(DevServer, Project)
    case output(ServerRun)
    case problem(title: String, detail: String)
}

/// Lets a row put a question in place of the list. The panel and the window each show only their own.
struct AskAboutServer {
    var show: @MainActor (ServerQuestion?) -> Void = { _ in }

    @MainActor func callAsFunction(_ question: ServerQuestion?) { show(question) }

    /// Starts the server, or shows what has to be settled first.
    @MainActor func start(_ id: StartCommand.ID, in project: Project, with runner: ServerRunner, approving command: StartCommand? = nil) {
        switch runner.start(id, in: project, approving: command) {
        case .started: show(nil)
        case .needsApproval(let command): show(.approve(command, project))
        case .failed(let reason): show(.problem(title: "\(project.name) couldn’t start", detail: reason))
        }
    }
}

extension EnvironmentValues {
    @Entry var askAboutServer = AskAboutServer()
}

/// Shows its content, or a question about a server in its place.
///
/// The question replaces the content because the menu bar panel closes when another window, like an alert, takes over.
struct ServerQuestions<Content: View>: View {
    @ViewBuilder let content: Content

    @State private var question: ServerQuestion?

    var body: some View {
        Group {
            if let question {
                ServerQuestionView(question: question)
            } else {
                content
            }
        }
        .environment(\.askAboutServer, AskAboutServer { question = $0 })
    }
}

private struct ServerQuestionView: View {
    let question: ServerQuestion

    @Environment(ServerRunner.self) private var runner
    @Environment(\.askAboutServer) private var ask

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            ScrollView {
                details
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Output opens at its end and follows new lines, and short output still starts at the top.
            .defaultScrollAnchor(isOutput ? .bottom : .top)
            .defaultScrollAnchor(.top, for: .alignment)
            HStack {
                Spacer()
                buttons
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var isOutput: Bool {
        if case .output = question { true } else { false }
    }

    private var title: String {
        switch question {
        case .approve(let command, let project): "Start \(command.name) in \(project.name)?"
        case .stop(let server, _): "Stop \(server.program)?"
        case .output(let run):
            switch run.state {
            case .ended(let code): code == 0 ? "\(name(run)) finished and closed" : "\(name(run)) closed with error \(code)"
            default: name(run)
            }
        case .problem(let title, _): title
        }
    }

    private func name(_ run: ServerRun) -> String {
        "\(run.command.name) in \(run.project.name)"
    }

    @ViewBuilder private var details: some View {
        switch question {
        case .approve(let command, _):
            VStack(alignment: .leading, spacing: 8) {
                Text(command.line).monospaced()
                VStack(alignment: .leading) {
                    ForEach(command.scripts, id: \.name) { script in
                        Text("\(script.name): \(script.text)")
                    }
                }
                .font(.callout.monospaced())
                .foregroundStyle(.secondary)
                Text("This runs the project’s own code. Wyskr asks again if the command changes.")
            }
        case .stop(let server, _):
            VStack(alignment: .leading, spacing: 8) {
                Text((server.folder as NSString).abbreviatingWithTildeInPath)
                Text(server.addresses.map(\.text), format: .list(type: .and))
                Text("Wyskr didn’t start this one. Stopping it also closes everything it started, and any unsaved work in it is lost.")
            }
        case .output(let run):
            Text(run.output.isEmpty ? "No output yet" : run.output).font(.callout.monospaced())
        case .problem(_, let detail):
            Text(detail)
        }
    }

    @ViewBuilder private var buttons: some View {
        switch question {
        case .approve(let command, let project):
            cancel
            Button("Start server") { ask.start(command.id, in: project, with: runner, approving: command) }
                .keyboardShortcut(.defaultAction)
        case .stop(let server, let project):
            cancel
            // Not the default, so pressing Return can't stop a server by accident.
            Button("Stop server", role: .destructive) { stop(server, in: project) }
        case .output(let run):
            Button("Done") {
                runner.dismiss(run)
                ask(nil)
            }
            .keyboardShortcut(.defaultAction)
        case .problem:
            Button("Done") { ask(nil) }.keyboardShortcut(.defaultAction)
        }
    }

    private var cancel: some View {
        Button("Cancel") { ask(nil) }.keyboardShortcut(.cancelAction)
    }

    private func stop(_ server: DevServer, in project: Project) {
        ask(nil)
        Task {
            switch await runner.stopOutside(server, in: project) {
            case .stopped: break
            case .changed:
                ask(.problem(title: "Nothing was stopped", detail: "\(server.program) already closed or changed. Check the list again."))
            case .stillRunning:
                ask(.problem(title: "\(server.program) is still running", detail: "It didn’t close when asked. Stop it from where you started it."))
            }
        }
    }
}
