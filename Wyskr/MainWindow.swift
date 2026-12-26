import SwiftUI
import WyskrCore

/// The window: every project on the left, and everything about one of them on the right.
struct MainWindow: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ProjectStore.self) private var store

    var body: some View {
        Questions(place: .window) {
            if store.projects.isEmpty, store.hasSearched {
                NoProjects()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // Its background would cover the top of the outline that `DropCue` draws.
                    .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
                    .toolbar {
                        AddButton()
                        if !settings.place.isInDock { AppMenu() }
                    }
            } else {
                ProjectSplit()
            }
        }
        .frame(minWidth: 640, minHeight: 400)
        .keepsProjectsCurrent()
        .addsDroppedFolders()
    }
}

private struct ProjectSplit: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ProjectStore.self) private var store
    @Environment(ServerMonitor.self) private var servers
    @Environment(\.arrangement) private var arrangement
    @Environment(\.loadingPhase) private var phase

    @State private var selection: Project.ID?
    @State private var search = ""
    /// Stays true, so a project added later doesn't hide the one that's open.
    @State private var hasSettled = false

    var body: some View {
        NavigationSplitView {
            Sidebar(projects: shown, selection: Binding { selected?.id } set: { selection = $0 })
            .overlay {
                if shown.isEmpty, !search.isEmpty { ContentUnavailableView.search(text: search) }
            }
            .searchable(text: $search, placement: .sidebar)
            .navigationSplitViewColumnWidth(min: 250, ideal: 250, max: 360)
            .toolbar { AddButton() }
        } detail: {
            if let project = selected {
                ProjectDetail(project: project).id(project.id)
                    .toolbar {
                        if !settings.place.isInDock { ToolbarItem(placement: .primaryAction) { AppMenu() } }
                    }
            } else {
                DetailPlaceholder()
            }
        }
        .onChange(of: isSettled, initial: true) {
            guard isSettled else { return }
            hasSettled = true
            // From here on it stays open, also when another project becomes the first in the list.
            if selection == nil { selection = selected?.id }
        }
    }

    /// Whether the first project in the list is known. A running one goes first, so opening one any earlier could swap it for another.
    private var isSettled: Bool {
        store.hasSearched && store.projects.allSatisfy(servers.hasLooked) && arrangement.isSettled || phase == .slow
    }

    private var shown: [Project] {
        search.isEmpty ? store.projects : store.projects.filter { $0.name.localizedStandardContains(search) }
    }

    /// The first project in the list until the person picks one, or when the one they picked is gone.
    private var selected: Project? {
        if let picked = store.projects.first(where: { $0.id == selection }) { return picked }
        guard isSettled || hasSettled else { return nil }
        return arrangement.groups(of: store.projects).first?.projects.first
    }
}

struct Sidebar: View {
    let projects: [Project]
    @Binding var selection: Project.ID?

    @Environment(ProjectStore.self) private var store
    @Environment(\.arrangement) private var arrangement

    private var placeholders: some View {
        ProjectPlaceholders { nameWidth in
            HStack(spacing: 6) {
                ProjectTitlePlaceholder(nameWidth: nameWidth)
                Spacer(minLength: 0)
                SyncMarks(state: nil, size: 16)
            }
            .selectionDisabled()
        }
    }

    var body: some View {
        List(selection: $selection) {
            ForEach(arrangement.groups(of: projects), id: \.kind) { group in
                Section {
                    ForEach(group.projects) { project in
                        SidebarRow(project: project).tag(project.id)
                            .contextMenu {
                                PinButton(project: project)
                                StartCommandButton(project: project)
                                RemoveProjectMenu(project: project)
                            }
                    }
                } header: {
                    GroupTitle(kind: group.kind, projects: group.projects)
                }
            }
            if !store.hasSearched {
                if store.projects.isEmpty {
                    Section { placeholders } header: { GroupTitle(kind: .idle, projects: []) }
                } else {
                    placeholders
                }
            }
        }
        .holdsProjectsUnderPointer()
    }
}

private struct SidebarRow: View {
    let project: Project

    @Environment(GitMonitor.self) private var git
    @Environment(ServerRunner.self) private var runner
    @Environment(\.arrangement) private var arrangement

    var body: some View {
        // Redraws every minute, so "5m ago" and the marks stay true.
        TimelineView(.everyMinute) { _ in
            let state = git.state(of: project)
            HStack(spacing: 6) {
                // Always two lines, so every row is the same height.
                VStack(alignment: .leading, spacing: 1) {
                    HStack {
                        ProjectName(project: project).truncationMode(.middle)
                        Spacer(minLength: 0)
                        // Beside the name, so the status keeps the whole line under it.
                        if runner.items(in: project).contains(where: \.hasClosed) {
                            ClosedLabel("Closed").font(.subheadline).fixedSize()
                        } else if arrangement.grouping == .gitStatus, runner.group(of: project) == .running {
                            // The heading only says so when the projects are grouped by what's running.
                            RunningLabel().font(.subheadline).fixedSize()
                        }
                    }
                    StatusLine(state: state).font(.subheadline).foregroundStyle(.secondary)
                }
                SyncMarks(state: state, size: 16, work: git.work(on: project))
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .help([project.path, git.state(of: project)?.fullText()].compactMap(\.self).joined(separator: "\n"))
    }
}

private extension ServerItem {
    @MainActor var hasClosed: Bool {
        if case .run(let run) = self { run.hasEnded } else { false }
    }
}

/// Stands in for a project's details until Wyskr knows which project is first.
struct DetailPlaceholder: View {
    var body: some View {
        Form {
            Section { StatusPlaceholder(text: "") }
            Section("Servers") { ServerPlaceholder(text: "") }
        }
        .formStyle(.grouped)
        // The list already says what Wyskr is looking for.
        .accessibilityHidden(true)
    }
}

/// Laid out like the status of a project that has a remote branch, which most have.
private struct StatusPlaceholder: View {
    var text = "Reading Git…"

    var body: some View {
        HStack(spacing: 8) {
            SyncMarks(state: nil, size: 22)
            TextPlaceholder(text: text, width: 130).foregroundStyle(.secondary)
        }
        Group {
            LabeledContent("Branch") { TextPlaceholder(text: "", width: 60) }
            LabeledContent("Uncommitted") { TextPlaceholder(text: "", width: 80) }
            // Its label depends on the remote branch.
            LabeledContent { TextPlaceholder(text: "", width: 110) } label: { TextPlaceholder(text: "", width: 130) }
        }
        .accessibilityHidden(true)
    }
}

/// Laid out like a `ServerRow`.
private struct ServerPlaceholder: View {
    var text = "Looking for servers…"

    var body: some View {
        HStack(spacing: 8) {
            CirclePlaceholder(size: RoundIcon.size)
            TextPlaceholder(text: text, width: 60).foregroundStyle(.secondary)
        }
    }
}

struct ProjectDetail: View {
    let project: Project

    @Environment(GitMonitor.self) private var git
    @Environment(ServerMonitor.self) private var servers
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
            Section {
                if !servers.hasLooked(at: project), items.isEmpty {
                    ServerPlaceholder()
                } else if items.isEmpty {
                    HStack {
                        Text("No servers").foregroundStyle(.secondary)
                        Spacer()
                        StartCommandButton(project: project).controlSize(.small)
                    }
                    .frame(minHeight: 26)
                }
                ForEach(items) { item in
                    ServerRow(item: item, project: project, isShowingOutput: item.id == shown.map { ServerItem.run($0).id }) {
                        chosen = ServerItem.run($0).id
                    }
                }
            } header: {
                HStack {
                    Text("Servers")
                    Spacer()
                    // Without a server, the button is in the row under this instead.
                    if !items.isEmpty { StartCommandButton(project: project).controlSize(.small) }
                }
                // The same with and without the button, so nothing moves when a command is set.
                .frame(minHeight: 20)
            }
        }
        .formStyle(.grouped)
    }

    private func output(_ run: ServerRun) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(run.hasEnded ? run.closedText() : run.command.isTyped ? "Output" : "Output from \(run.command.name)").font(.headline)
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
            TimelineView(.everyMinute) { _ in
                HStack(spacing: 8) {
                    SyncMarks(state: .status(status), size: 22, work: git.work(on: project))
                    Text(status.headline()).fontWeight(.semibold)
                    Spacer(minLength: 8)
                    WorkNote(work: git.work(on: project))
                }
            }
            LabeledContent("Branch", value: status.headText)
            LabeledContent("Uncommitted", value: status.changesText)
            // Redraws every minute, so "5 minutes ago" stays true.
            TimelineView(.everyMinute) { _ in
                if case .compared(let upstream, _, _) = status.remote {
                    LabeledContent("Compared with \(upstream)", value: status.fetchText().map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? status.remoteText)
                        .help(status.gitHubCheck == nil
                            ? "Wyskr never fetches, so commits newer than the last fetch don’t show here."
                            : "Wyskr asked GitHub for this branch’s latest commit. It never fetches, so it can’t count new ones.")
                } else {
                    LabeledContent("Remote", value: status.remoteText)
                }
            }
        case let state?:
            Text(state.summary).foregroundStyle(.secondary)
        case nil:
            StatusPlaceholder()
        }
    }
}
