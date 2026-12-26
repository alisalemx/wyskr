import SwiftUI
import WyskrCore

/// The window: every project on the left, and everything about one of them on the right.
struct MainWindow: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ProjectStore.self) private var store
    @Environment(ServerRunner.self) private var runner

    @State private var selection: Project.ID?
    @State private var search = ""

    var body: some View {
        Questions(place: .window) {
            if store.projects.isEmpty {
                Group {
                    if store.hasSearched { NoProjects() } else { Color.clear }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toolbar {
                    AddMenu()
                    if !settings.place.isInDock { AppMenu() }
                }
            } else {
                split
            }
        }
        .frame(minWidth: 640, minHeight: 400)
        .keepsProjectsCurrent()
    }

    private var split: some View {
        NavigationSplitView {
            Sidebar(projects: shown, selection: Binding { selected?.id } set: { selection = $0 })
            .overlay {
                if shown.isEmpty { ContentUnavailableView.search(text: search) }
            }
            .searchable(text: $search, placement: .sidebar)
            .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 360)
            .toolbar { AddMenu() }
        } detail: {
            if let project = selected {
                ProjectDetail(project: project).id(project.id)
                    .toolbar {
                        if !settings.place.isInDock { ToolbarItem(placement: .primaryAction) { AppMenu() } }
                    }
            }
        }
    }

    private var shown: [Project] {
        search.isEmpty ? store.projects : store.projects.filter { $0.name.localizedStandardContains(search) }
    }

    /// The first project in the list until the person picks one, or when the one they picked is gone.
    private var selected: Project? {
        store.projects.first { $0.id == selection } ?? runner.groups(of: store.projects).first?.projects.first
    }
}

struct Sidebar: View {
    let projects: [Project]
    @Binding var selection: Project.ID?

    @Environment(ServerRunner.self) private var runner

    var body: some View {
        List(selection: $selection) {
            ForEach(runner.groups(of: projects), id: \.activity) { group in
                Section(group.activity.title) {
                    ForEach(group.projects) { project in
                        SidebarRow(project: project).tag(project.id)
                            .contextMenu { RemoveProjectMenu(project: project) }
                    }
                }
            }
        }
    }
}

private struct SidebarRow: View {
    let project: Project

    @Environment(GitMonitor.self) private var git
    @Environment(ServerRunner.self) private var runner

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack {
                Text(project.name)
                Spacer()
                if runner.items(in: project).contains(where: \.hasClosed) {
                    ClosedLabel("Closed").font(.subheadline)
                }
            }
            if case .status(let status)? = git.state(of: project), status.changes > 0 || !status.isEven {
                TimelineView(.everyMinute) { _ in
                    ViewThatFits(in: .horizontal) {
                        Text(news(status, remote: status.remoteText))
                        Text(news(status, remote: status.shortRemoteText))
                    }
                }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .help(project.path)
    }

    /// Only what needs attention, so a project with nothing to do is just its name.
    private func news(_ status: GitStatus, remote: String) -> String {
        [status.changes > 0 ? status.changesText : nil, status.isEven ? nil : remote, status.isEven ? nil : status.fetchText(short: true)]
            .compactMap(\.self).joined(separator: " · ")
    }
}

private extension ServerItem {
    @MainActor var hasClosed: Bool {
        if case .run(let run) = self { run.hasEnded } else { false }
    }
}

struct ProjectDetail: View {
    let project: Project

    @Environment(GitMonitor.self) private var git
    @Environment(ServerRunner.self) private var runner
    /// The server whose output is shown. Until the person picks one, it's one that closed, or else the first.
    @State private var chosen: ServerItem.ID?

    var body: some View {
        let items = runner.items(in: project)
        let run = shownRun(in: items)
        // The output gets the room that's left, and everything scrolls when there isn't enough.
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                facts(items, shown: run).scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
                if let run { output(run).frame(minHeight: 180, idealHeight: 180, maxHeight: .infinity) }
                Spacer(minLength: 0).layoutPriority(-1)
            }
            ScrollView {
                facts(items, shown: run).scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
                if let run { output(run).frame(height: 220) }
            }
        }
        .navigationTitle(project.name)
        .navigationSubtitle(project.displayPath)
    }

    private func facts(_ items: [ServerItem], shown: ServerRun?) -> some View {
        Form {
            Section { status }
            Section("Servers") {
                if items.isEmpty {
                    Text("No servers. Wyskr starts the dev scripts in a project’s package.json.").foregroundStyle(.secondary)
                }
                ForEach(items) { item in
                    ServerRow(item: item, project: project, isShowingOutput: item.id == shown.map { ServerItem.run($0).id }) {
                        chosen = ServerItem.run($0).id
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func output(_ run: ServerRun) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(run.hasEnded ? run.closedText() : "Output from \(run.command.name)").font(.headline)
                Spacer()
                if run.hasEnded { Button("Clear output") { runner.dismiss(run) } }
            }
            if run.hasFailed {
                Text("Fix the error in its last output, then start it again.").foregroundStyle(.secondary)
            }
            ServerOutput(run: run)
        }
        .padding([.horizontal, .bottom], 20)
    }

    private func shownRun(in items: [ServerItem]) -> ServerRun? {
        let runs = items.compactMap { item in
            if case .run(let run) = item { (id: item.id, run: run) } else { nil }
        }
        return (runs.first { $0.id == chosen } ?? runs.first { $0.run.hasEnded } ?? runs.first)?.run
    }

    @ViewBuilder private var status: some View {
        switch git.state(of: project) {
        case .status(let status)?:
            LabeledContent("Branch", value: status.headText)
            LabeledContent("Uncommitted", value: status.changesText)
            // Redraws every minute, so "5 minutes ago" stays true.
            TimelineView(.everyMinute) { _ in
                if case .compared(let upstream, _, _) = status.remote {
                    LabeledContent("Compared with \(upstream)", value: [status.remoteText, status.fetchText()].compactMap(\.self).joined(separator: " · "))
                        .help("Wyskr never fetches, so commits newer than the last fetch don’t show here.")
                } else {
                    LabeledContent("Remote", value: status.remoteText)
                }
            }
        case let state?:
            Text(state.summary).foregroundStyle(.secondary)
        case nil:
            Text("Reading Git…").foregroundStyle(.secondary)
        }
    }
}
