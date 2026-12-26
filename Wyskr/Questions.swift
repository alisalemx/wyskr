import SwiftUI
import WyskrCore

/// Something the person has to answer or read before going on.
enum Question {
    case approve(StartCommand, Project)
    case startCommand(Project)
    case stop(OutsideRun, Project)
    /// Servers in several projects, with at least one that Wyskr didn't start.
    case stopSeveral(ServersToStop)
    /// Why a server closed by itself.
    case closed(ServerRun)
    case problem(title: String, detail: String)
    case remove([Project])
    case removeParentFolder(ParentFolder)
}

/// Lets a row ask a question. The panel and the window each show only their own.
struct Ask {
    var show: @MainActor (Question?) -> Void = { _ in }

    @MainActor func callAsFunction(_ question: Question?) { show(question) }

    /// Starts the server, or shows what has to be settled first.
    @MainActor func start(_ id: StartCommand.ID, in project: Project, with runner: ServerRunner, approving command: StartCommand? = nil) {
        switch runner.start(id, in: project, approving: command) {
        case .started: show(nil)
        case .needsApproval(let command): show(.approve(command, project))
        case .failed(let reason): show(.problem(title: "\(project.name) couldn’t start", detail: reason))
        }
    }

    /// Stops the servers, and says which ones are still running afterwards.
    @MainActor func stop(_ servers: ServersToStop, with runner: ServerRunner) {
        show(nil)
        Task {
            let left = await runner.stop(servers)
            guard !left.isEmpty else { return }
            func names(_ result: ServerRunner.StopResult) -> [String] {
                left.filter { $0.result == result }.map { "\($0.server.run.name) in \($0.server.project.name)" }
            }
            let open = names(.stillRunning), changed = names(.changed)
            show(.problem(
                title: left.count == 1 ? "1 server is still running" : "\(left.count) servers are still running",
                detail: [
                    open.isEmpty ? nil : "\(open.formatted(.list(type: .and))) didn’t close when asked. Stop \(open.count == 1 ? "it from where you started it" : "them from where you started them").",
                    changed.isEmpty ? nil : "\(changed.formatted(.list(type: .and))) changed in the meantime, so Wyskr left \(changed.count == 1 ? "it" : "them") alone. Check the list again.",
                ].compactMap(\.self).joined(separator: "\n\n")))
        }
    }
}

extension EnvironmentValues {
    @Entry var ask = Ask()
}

/// Shows its content, and a question when there is one.
struct Questions<Content: View>: View {
    enum Place {
        /// The question takes the panel's place, because the panel closes when another window, like an alert, takes over.
        case panel
        /// The question is a sheet over the window.
        case window
    }

    let place: Place
    @ViewBuilder let content: Content

    @Environment(ServerRunner.self) private var runner
    @State private var asked: Question?

    /// Nothing once a closed server's output was cleared or the server started again, which can happen in another place.
    private var question: Question? {
        if case .closed(let run) = asked, runner.run(of: run.command.id) !== run { nil } else { asked }
    }

    var body: some View {
        Group {
            switch place {
            case .panel:
                if let question { QuestionView(question: question) } else { content }
            case .window:
                content.sheet(isPresented: Binding { question != nil } set: { if !$0 { asked = nil } }) {
                    if let question { QuestionView(question: question).frame(width: 400) }
                }
            }
        }
        .environment(\.ask, Ask { asked = $0 })
        // Forgets it too, because the output can contain passwords or keys.
        .onChange(of: question == nil) { if question == nil { asked = nil } }
    }
}

extension ServerRun {
    /// Names the project too when nothing else on screen does.
    func closedText(in project: Project? = nil) -> String {
        guard case .ended(let code) = state else { return "" }
        let name = project.map { "\(command.name) in \($0.name)" } ?? command.name
        return code == 0 ? "\(name) finished and closed" : "\(name) closed with error \(code)"
    }

    var hasFailed: Bool {
        if case .ended(let code) = state { code != 0 } else { false }
    }
}

/// The last part of what a server printed. It opens at the end and follows new lines, and short output starts at the top.
struct ServerOutput: View {
    let run: ServerRun

    var body: some View {
        ScrollView {
            Text(run.output.isEmpty ? "No output yet" : run.output)
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentMargins(10, for: .scrollContent)
        .defaultScrollAnchor(.bottom)
        .defaultScrollAnchor(.top, for: .alignment)
        .background(.quinary, in: .rect(cornerRadius: 10))
    }
}

struct QuestionView: View {
    let question: Question

    @Environment(ServerRunner.self) private var runner
    @Environment(ProjectStore.self) private var store
    @Environment(\.ask) private var ask

    var body: some View {
        if case .startCommand(let project) = question { StartCommandForm(project: project) } else { answer }
    }

    private var answer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            if case .closed(let run) = question {
                if run.hasFailed {
                    Text("Fix the error in its last output, then start it again.").foregroundStyle(.secondary)
                }
                ServerOutput(run: run).frame(height: 200)
            } else {
                // Only scrolls when it's too long, like a command with many scripts.
                ViewThatFits(in: .vertical) {
                    detailsText
                    ScrollView { detailsText }
                }
                .frame(maxHeight: 320)
                .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                buttons
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var detailsText: some View {
        details
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: String {
        switch question {
        // A typed line can be long, and it's right under this.
        case .approve(let command, let project): command.isTyped ? "Start \(project.name)?" : "Start \(command.name) in \(project.name)?"
        case .startCommand: ""
        case .stop(let run, let project): run.isScript ? "Stop \(run.name) in \(project.name)?" : "Stop \(run.name)?"
        case .stopSeveral(let servers): "Stop \(servers.count) servers?"
        case .closed(let run): run.closedText(in: run.project)
        case .problem(let title, _): title
        case .remove(let projects): "Remove \(projects.count) projects?"
        case .removeParentFolder(let parent): "Remove “\(parent.displayPath)”?"
        }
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
                if command.isTyped {
                    Text("It runs in \((command.id.folder as NSString).abbreviatingWithTildeInPath).")
                }
                Text("This runs the project’s own code. Wyskr asks again if the command changes.")
            }
        case .stop(let run, _):
            VStack(alignment: .leading, spacing: 8) {
                OutsideRunFacts(run: run)
                Text("Wyskr didn’t start this one. Stopping it also closes everything it started, and any unsaved work in it is lost.")
            }
        case .stopSeveral(let servers):
            VStack(alignment: .leading, spacing: 12) {
                // First, so the ones under it add up to the number in the title.
                if !servers.own.isEmpty {
                    Text("Wyskr started \(servers.own.count) of them: \(servers.ownNames).")
                }
                ForEach(servers.outside) { server in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(server.run.name) in \(server.project.name)").fontWeight(.medium)
                        OutsideRunFacts(run: server.run)
                    }
                }
                Text(servers.outside.count == 1
                    ? "Wyskr didn’t start this one. Stopping it also closes everything it started, and any unsaved work in it is lost."
                    : "Wyskr didn’t start these \(servers.outside.count). Stopping them also closes everything they started, and any unsaved work in them is lost.")
            }
        case .closed, .startCommand:
            EmptyView()
        case .problem(_, let detail):
            Text(detail)
        case .remove(let projects):
            VStack(alignment: .leading, spacing: 8) {
                Text(projects.map(\.name), format: .list(type: .and))
                Text("Wyskr stops showing them. The folders and their files stay on your Mac.")
            }
        case .removeParentFolder(let parent):
            let count = store.projectsLeaving(with: parent).count
            Text("Wyskr stops showing the \(count == 1 ? "project" : "\(count) projects") it found there. The folder and its files stay on your Mac.")
        }
    }

    @ViewBuilder private var buttons: some View {
        switch question {
        case .approve(let command, let project):
            cancel
            Button("Start server") { ask.start(command.id, in: project, with: runner, approving: command) }
                .keyboardShortcut(.defaultAction)
        case .stop(let run, let project):
            cancel
            // Not the default, so pressing Return can't stop a server by accident.
            Button("Stop server", role: .destructive) { stop(run, in: project) }
        case .stopSeveral(let servers):
            cancel
            Button("Stop \(servers.count) servers", role: .destructive) { ask.stop(servers, with: runner) }
        case .closed(let run):
            Button("Start server") { ask.start(run.command.id, in: run.project, with: runner) }
            Button("Done") {
                runner.dismiss(run)
                ask(nil)
            }
            .keyboardShortcut(.defaultAction)
        case .startCommand:
            EmptyView()
        case .problem:
            Button("Done") { ask(nil) }.keyboardShortcut(.defaultAction)
        case .remove(let projects):
            cancel
            Button("Remove \(projects.count) projects") {
                ask(nil)
                store.remove(projects)
            }
            .keyboardShortcut(.defaultAction)
        case .removeParentFolder(let parent):
            cancel
            Button("Remove folder") {
                ask(nil)
                Task { await store.removeParentFolder(parent) }
            }
            .keyboardShortcut(.defaultAction)
        }
    }

    private var cancel: some View {
        Button("Cancel") { ask(nil) }.keyboardShortcut(.cancelAction)
    }

    private func stop(_ run: OutsideRun, in project: Project) {
        ask(nil)
        Task {
            switch await runner.stopOutside(run, in: project) {
            case .stopped: break
            case .changed:
                ask(.problem(title: "Nothing was stopped", detail: "\(run.name) already closed or changed. Check the list again."))
            case .stillRunning:
                ask(.problem(title: "\(run.name) is still running", detail: "It didn’t close when asked. Stop it from where you started it."))
            }
        }
    }
}

private extension ServersToStop {
    /// The ones Wyskr started, by project, like "api and web in driftwood".
    @MainActor var ownNames: String {
        let projects = own.map(\.project).reduce(into: [Project]()) { if !$0.contains($1) { $0.append($1) } }
        return projects.map { project in
            let names = own.filter { $0.project == project }.map(\.command.name)
            return "\(names.formatted(.list(type: .and))) in \(project.name)"
        }.joined(separator: "; ")
    }
}

/// What a server from outside Wyskr is, so the person can tell that it's the right one before stopping it.
private struct OutsideRunFacts: View {
    let run: OutsideRun

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
            if run.isScript {
                GridRow {
                    Text(programs.count == 1 ? "Program" : "Programs").foregroundStyle(.secondary)
                    Text(programs, format: .list(type: .and))
                }
            }
            GridRow {
                Text("Folder").foregroundStyle(.secondary)
                Text((run.folder as NSString).abbreviatingWithTildeInPath)
            }
            GridRow {
                Text(addresses.count == 1 ? "Address" : "Addresses").foregroundStyle(.secondary)
                Text(addresses, format: .list(type: .and))
            }
        }
    }

    /// Each program once, in the order of their addresses.
    private var programs: [String] {
        run.servers.map(\.program).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    private var addresses: [String] {
        run.servers.flatMap(\.addresses).map(\.text)
    }
}
