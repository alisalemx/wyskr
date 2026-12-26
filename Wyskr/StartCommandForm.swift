import SwiftUI
import WyskrCore

/// Opens the form that sets how a project's server starts. It's only there for a project where Wyskr finds no server
/// itself, or one that already has a command.
struct StartCommandButton: View {
    let project: Project

    @Environment(ProjectStore.self) private var store
    @Environment(ServerMonitor.self) private var servers
    @Environment(\.ask) private var ask

    var body: some View {
        if store.startCommands[project.id] != nil {
            Button("Change start command…") { ask(.startCommand(project)) }
        } else if servers.hasLooked(at: project), servers.commands(in: project).isEmpty {
            Button("Set start command…") { ask(.startCommand(project)) }
        }
    }
}

/// Picks one of the project's scripts, or takes any other command. Saving never starts anything.
struct StartCommandForm: View {
    let project: Project

    @Environment(ProjectStore.self) private var store
    @Environment(ServerMonitor.self) private var servers
    @Environment(\.ask) private var ask
    @State private var line = ""
    @State private var scripts: [StartCommand] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Start command for \(project.name)").font(.headline)
            if !scripts.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Pick a script")
                    ScrollViewReader { list in
                        List(scripts, selection: Binding { scripts.first { $0.line == line }?.id } set: { id in
                            if let script = scripts.first(where: { $0.id == id }) { line = script.line }
                        }) { script in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(script.name)
                                Text(script.scripts.first { $0.name == script.id.script }?.text ?? "")
                                    .font(.subheadline.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            .lineLimit(1)
                            .accessibilityElement(children: .combine)
                        }
                        // Shows the one that's set, which can be far down.
                        .task {
                            // The list only scrolls once it has its rows.
                            try? await Task.sleep(for: .milliseconds(50))
                            if let set = scripts.first(where: { $0.line == line }) { list.scrollTo(set.id, anchor: .center) }
                        }
                    }
                    .listStyle(.bordered)
                    .frame(height: min(CGFloat(scripts.count) * 40 + 12, 220))
                    .accessibilityLabel("Scripts")
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(scripts.isEmpty ? "Command" : "Or type a command")
                TextField("Command", text: $line, prompt: Text("For example, python3 -m http.server"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .monospaced()
                    .autocorrectionDisabled()
            }
            Text("It runs in \(project.displayPath). Wyskr saves it in its own settings and changes nothing in the project.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if store.startCommands[project.id] != nil { Button("Remove command") { save(nil) } }
                Spacer()
                Button("Cancel") { ask(nil) }.keyboardShortcut(.cancelAction)
                Button("Save command") { save(line) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(line.allSatisfy(\.isWhitespace))
            }
        }
        .padding()
        .onAppear {
            scripts = StartCommand.scripts(in: project)
            line = store.startCommands[project.id] ?? ""
        }
    }

    private func save(_ line: String?) {
        store.setStartCommand(line, for: project)
        ask(nil)
        // Right away, so the list doesn't wait for the next look.
        Task { await servers.look() }
    }
}
