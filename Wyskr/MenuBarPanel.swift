import AppKit
import SwiftUI
import WyskrCore

/// The menu bar panel. It follows the Mac's own Wi-Fi menu, so it has the system's material behind it, sections with
/// dividers between them, round icons, and plain menu items at the end.
struct MenuBarPanel: View {
    @Environment(RightClickMenu.self) private var rightClickMenu
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Questions(place: .panel) { PanelList() }
            .environment(\.closePanel, dismiss)
            .holdsProjectsUnderPointer()
            .frame(width: Self.width)
            .keepsProjectsCurrent()
            .onAppear { rightClickMenu.closePanel = dismiss }
    }

    static let width: CGFloat = 360
    static let inset: CGFloat = 14
}

private struct PanelList: View {
    @Environment(ProjectStore.self) private var store
    @Environment(GitMonitor.self) private var git
    @Environment(\.arrangement) private var arrangement
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.closePanel) private var closePanel

    @State private var listHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Wyskr").font(.headline)
                Spacer()
                WorkNote(work: git.work)
                if !store.projects.isEmpty {
                    RefreshButton().labelStyle(.iconOnly).buttonStyle(.borderless).fixedSize()
                }
                AddButton()
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .fixedSize()
                    // The button's own edge is wider than its icon, and the icon is what lines up with the dividers.
                    .padding(.trailing, -1)
            }
            .padding(.horizontal, MenuBarPanel.inset)
            .padding(.vertical, 10)

            PanelDivider()

            if !store.projects.isEmpty || !store.hasSearched {
                ScrollView {
                    list.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                // As tall as the list until it reaches the bottom of the screen.
                .frame(height: min(max(listHeight, 1), maxHeight))
            } else {
                NoProjects().frame(maxWidth: .infinity)
            }

            PanelDivider()

            VStack(spacing: 0) {
                AppItems(openWindow: openWindow, openSettings: openSettings, closePanel: closePanel)
            }
            .buttonStyle(MenuItemStyle())
            .padding(5)
        }
    }

    private var maxHeight: CGFloat {
        min(600, (NSScreen.main?.visibleFrame.height ?? 800) - 160)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.projects.isEmpty {
                PanelHeading(kind: .idle, projects: [])
                    .padding(.horizontal, MenuBarPanel.inset)
                    .padding(.vertical, 8)
            }
            let groups = arrangement.groups(of: store.projects)
            ForEach(groups, id: \.kind) { group in
                if group.kind != groups.first?.kind { PanelDivider() }
                PanelGroup(kind: group.kind, projects: group.projects)
            }
            ProjectPlaceholders { nameWidth in
                HStack(spacing: 8) {
                    CirclePlaceholder(size: RoundIcon.size)
                    ProjectTitlePlaceholder(nameWidth: nameWidth)
                    Spacer(minLength: 0)
                    SyncMarks(state: nil)
                }
                .padding(.vertical, 4)
            }
            .padding(.horizontal, MenuBarPanel.inset)
            if store.projects.isEmpty { Color.clear.frame(height: 6) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PanelHeading: View {
    let kind: ProjectGroup
    let projects: [Project]

    var body: some View {
        GroupTitle(kind: kind, projects: projects)
            .fontWeight(.semibold)
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A heading with its projects. A group with nothing to do folds away, and so does a folder, except for its projects with something running.
private struct PanelGroup: View {
    let kind: ProjectGroup
    let projects: [Project]

    @Environment(ServerRunner.self) private var runner
    @AppStorage private var isOpen: Bool

    init(kind: ProjectGroup, projects: [Project]) {
        self.kind = kind
        self.projects = projects
        // The others never read or change theirs, but an empty key crashes.
        _isOpen = AppStorage(wrappedValue: true, kind.openKey ?? "showsProjects")
    }

    var body: some View {
        let isActive = { (project: Project) in [.running, .closed].contains(runner.group(of: project)) }
        let shown = kind.openKey == nil || isOpen ? projects : projects.filter(isActive)
        if kind.openKey == nil {
            PanelHeading(kind: kind, projects: projects)
                .padding(.horizontal, MenuBarPanel.inset)
                .padding(.top, 8)
                // A project with its servers has room of its own above it.
                .padding(.bottom, shown.first.map(isActive) ?? false ? 0 : 8)
        } else {
            foldingHeading(hidden: isOpen ? [] : projects.filter { !isActive($0) })
                .padding(.bottom, shown.first.map(isActive) ?? false ? -8 : 0)
        }
        ForEach(Array(zip(shown, [nil] + shown)), id: \.0.id) { project, previous in
            if let previous, isActive(project) || isActive(previous) {
                // Only a project with its servers has room of its own on the side of the line.
                if !isActive(previous) { Color.clear.frame(height: 6) }
                // Inside a folder, a line would look like the start of another one.
                if !kind.isFolder { PanelDivider() }
                if !isActive(project) { Color.clear.frame(height: 6) }
            }
            if isActive(project) { ActiveProject(project: project) } else { IdleProject(project: project) }
        }
        if let last = shown.last, !isActive(last) { Color.clear.frame(height: 6) }
    }

    private func foldingHeading(hidden: [Project]) -> some View {
        Button { isOpen.toggle() } label: {
            HStack {
                PanelHeading(kind: kind, projects: projects)
                Spacer()
                if !isOpen {
                    HStack(spacing: 4) {
                        if kind != .idle, !hidden.isEmpty {
                            Text("\(hidden.count) hidden").font(.subheadline).foregroundStyle(.secondary)
                        }
                        // The other headings already say it.
                        if kind == .idle || kind.isFolder { NotSyncedCount(projects: hidden, isAfterText: kind.isFolder) }
                    }
                    .fixedSize()
                }
                Image(systemName: "chevron.right")
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
            }
        }
        .buttonStyle(MenuItemStyle())
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
    }
}

private extension ProjectGroup {
    /// Where Wyskr remembers whether the group is open. Only the groups with nothing to do and the folders fold away.
    var openKey: String? {
        switch self {
        case .idle: "showsIdleProjects"
        case .unsure: "showsUnsureProjects"
        case .synced: "showsSyncedProjects"
        case .notGit: "showsOtherProjects"
        // Without a path's dots, because macOS reads a dot in a key as a step to another value and never says that it changed.
        case .folder(let folder): "showsFolder " + (folder.path.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? folder.path)
        case .unwatched: "showsUnwatchedProjects"
        default: nil
        }
    }

    /// Whether it's one of the headings by folder.
    var isFolder: Bool {
        switch self {
        case .folder, .unwatched: true
        default: false
        }
    }
}

/// A project with something running or just closed, with every server it has.
private struct ActiveProject: View {
    let project: Project

    @Environment(ServerRunner.self) private var runner
    @Environment(\.ask) private var ask

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ProjectTitle(project: project).fontWeight(.semibold)
            ForEach(runner.items(in: project)) { item in
                ServerRow(item: item, project: project, hasOutputButton: false) { ask(.closed($0)) }
            }
        }
        .padding(.horizontal, MenuBarPanel.inset)
        .padding(.vertical, 8)
        .contentShape(.rect)
        .contextMenu {
            PinButton(project: project)
            RemoveProjectMenu(project: project)
        }
    }
}

/// A project with nothing running, on one row. One with several servers opens to show each of them.
private struct IdleProject: View {
    let project: Project

    @Environment(ServerMonitor.self) private var servers
    @Environment(ServerRunner.self) private var runner
    @Environment(\.ask) private var ask
    @State private var isOpen = false

    var body: some View {
        let items = runner.items(in: project)
        VStack(alignment: .leading, spacing: 6) {
            if items.count > 1 {
                Button { isOpen.toggle() } label: {
                    HStack(spacing: 8) {
                        RoundIcon(systemName: "chevron.right").rotationEffect(.degrees(isOpen ? 90 : 0))
                            .help("\(items.count) servers")
                        ProjectTitle(project: project)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityValue("\(items.count) servers, \(isOpen ? "expanded" : "collapsed")")
                if isOpen {
                    ForEach(items) { item in
                        ServerRow(item: item, project: project, hasOutputButton: false) { ask(.closed($0)) }
                    }
                    .padding(.leading, 34)
                }
            } else {
                HStack(spacing: 8) {
                    if case .ready(let command)? = items.first {
                        StartButton(command: command, project: project)
                    } else if !servers.hasLooked(at: project) {
                        CirclePlaceholder(size: RoundIcon.size)
                    } else {
                        RoundIcon(systemName: "folder").help("No servers").accessibilityLabel("No servers")
                    }
                    ProjectTitle(project: project)
                }
            }
        }
        .padding(.horizontal, MenuBarPanel.inset)
        .padding(.vertical, 4)
        .contentShape(.rect)
        .contextMenu {
            PinButton(project: project)
            RemoveProjectMenu(project: project)
        }
    }
}

/// A project's name and branch with its Git status in one line under them, and its marks at the end.
private struct ProjectTitle: View {
    let project: Project

    @Environment(GitMonitor.self) private var git

    var body: some View {
        // Redraws every minute, so "5m ago" and the marks stay true.
        TimelineView(.everyMinute) { _ in
            let state = git.state(of: project)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    NameAndBranch(spacing: 6) {
                        ProjectName(project: project)
                        if case .status(let status)? = state {
                            Text(status.headText).modifier(Quiet())
                        }
                    }
                    // The end often tells two long names apart, so the middle goes first.
                    .truncationMode(.middle)
                    StatusLine(state: state).modifier(Quiet())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                SyncMarks(state: state, work: git.work(on: project))
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .help([project.path, git.state(of: project)?.fullText()].compactMap(\.self).joined(separator: "\n"))
    }

    private struct Quiet: ViewModifier {
        func body(content: Content) -> some View {
            content.font(.subheadline).fontWeight(.regular).foregroundStyle(.secondary)
        }
    }
}

/// Puts a branch beside its project's name. When they don't both fit, a short one stays whole and the long one gets the room
/// that's left. Two long ones share the line, with a little more for the name.
private struct NameAndBranch: Layout {
    let spacing: CGFloat

    private static let nameShare = 0.55

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = sizes(in: proposal.width ?? .infinity, subviews)
        let baseline = baseline(of: subviews, sizes)
        return CGSize(
            width: sizes.map(\.width).reduce(0, +) + spacing * CGFloat(max(sizes.count - 1, 0)),
            height: zip(subviews, sizes).map { baseline - $0[.firstTextBaseline, $1] + $1.height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = sizes(in: bounds.width, subviews)
        let baseline = baseline(of: subviews, sizes)
        var x = bounds.minX
        for (view, size) in zip(subviews, sizes) {
            view.place(at: CGPoint(x: x, y: bounds.minY + baseline - view[.firstTextBaseline, size]), proposal: ProposedViewSize(size))
            x += size.width + spacing
        }
    }

    private func sizes(in width: CGFloat, _ subviews: Subviews) -> [CGSize] {
        guard subviews.count == 2 else { return subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)) } }
        let room = max(width - spacing, 0)
        let branch = subviews[1].sizeThatFits(.unspecified).width
        let name = subviews[0].sizeThatFits(ProposedViewSize(width: max(room * Self.nameShare, room - branch), height: nil))
        // A shortened name can come out narrower than its share, and the branch gets the difference.
        return [name, subviews[1].sizeThatFits(ProposedViewSize(width: room - name.width, height: nil))]
    }

    private func baseline(of subviews: Subviews, _ sizes: [CGSize]) -> CGFloat {
        zip(subviews, sizes).map { $0[.firstTextBaseline, $1] }.max() ?? 0
    }
}

private extension LayoutSubview {
    subscript(guide: VerticalAlignment, size: CGSize) -> CGFloat { dimensions(in: ProposedViewSize(size))[guide] }
}

/// How many projects need attention, for a heading that's folded away.
private struct NotSyncedCount: View {
    let projects: [Project]
    /// Puts a dot before it, like between the parts of a status.
    let isAfterText: Bool

    @Environment(GitMonitor.self) private var git

    var body: some View {
        let count = projects.count { git.state(of: $0)?.marks().contains(where: \.needsAttention) ?? false }
        if count > 0 {
            if isAfterText { Text("·").font(.subheadline).foregroundStyle(.secondary) }
            Text("\(count) not synced").font(.subheadline)
        }
    }
}

private struct PanelDivider: View {
    var body: some View {
        Divider().padding(.horizontal, MenuBarPanel.inset)
    }
}

/// A row that lights up under the pointer, like an item in a menu.
private struct MenuItemStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Item(configuration: configuration) }

    private struct Item: View {
        let configuration: Configuration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, MenuBarPanel.inset - 5)
                .padding(.vertical, 5)
                .background(isHovered || configuration.isPressed ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 9))
                .contentShape(.rect)
                .onHover { isHovered = $0 }
        }
    }
}
