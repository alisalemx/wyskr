import AppKit
import SwiftUI
import WyskrCore

/// The menu bar panel. It follows the Mac's own Wi-Fi menu, so it has the system's material behind it, sections with
/// dividers between them, round icons, and plain menu items at the end.
struct MenuBarPanel: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Questions(place: .panel) { PanelList() }
            .environment(\.closePanel, dismiss)
            .frame(width: Self.width)
            .keepsProjectsCurrent()
    }

    static let width: CGFloat = 360
    static let inset: CGFloat = 14
}

private struct PanelList: View {
    @Environment(ProjectStore.self) private var store
    @Environment(GitMonitor.self) private var git
    @Environment(ServerRunner.self) private var runner
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.closePanel) private var closePanel

    @AppStorage("showsIdleProjects") private var showsIdle = true
    @State private var listHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Wyskr").font(.headline)
                Spacer()
                WorkNote(work: git.work)
                AddMenu()
                    .labelStyle(.iconOnly)
                    .menuStyle(.button)
                    .buttonStyle(.borderless)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    // The button's own edge is wider than its icon, and the icon is what lines up with the dividers.
                    .padding(.trailing, -5)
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
                Button("Open Wyskr") {
                    closePanel?()
                    openWindow(id: WyskrApp.windowID)
                    NSApp.activate()
                }
                Button("Settings…") {
                    closePanel?()
                    // First, because macOS may not open Settings for an app that isn't in front.
                    NSApp.activate()
                    openSettings()
                }
                Button("Quit") { NSApp.terminate(nil) }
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
                heading(.idle, [])
                    .padding(.horizontal, MenuBarPanel.inset)
                    .padding(.vertical, 8)
            }
            ForEach(runner.groups(of: store.projects), id: \.activity) { group in
                if group.activity != runner.groups(of: store.projects).first?.activity { PanelDivider() }
                if group.activity == .idle {
                    Button { showsIdle.toggle() } label: {
                        HStack {
                            heading(group.activity, group.projects)
                            Spacer()
                            if !showsIdle { NotSyncedCount(projects: group.projects) }
                            Image(systemName: "chevron.right")
                                .fontWeight(.semibold)
                                .foregroundStyle(.secondary)
                                .rotationEffect(.degrees(showsIdle ? 90 : 0))
                        }
                    }
                    .buttonStyle(MenuItemStyle())
                    .padding(.horizontal, 5)
                    .padding(.vertical, 3)
                    .accessibilityValue(showsIdle ? "Expanded" : "Collapsed")
                    if showsIdle {
                        ForEach(group.projects) { IdleProject(project: $0) }
                        Color.clear.frame(height: 6)
                    }
                } else {
                    heading(group.activity, group.projects)
                        .padding(.horizontal, MenuBarPanel.inset)
                        .padding(.top, 8)
                    ForEach(group.projects) { project in
                        if project != group.projects.first { PanelDivider() }
                        ActiveProject(project: project)
                    }
                }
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

    private func heading(_ activity: ProjectActivity, _ projects: [Project]) -> some View {
        GroupTitle(activity: activity, projects: projects)
            .fontWeight(.semibold)
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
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
        .contextMenu { RemoveProjectMenu(project: project) }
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
        .contextMenu { RemoveProjectMenu(project: project) }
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
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(project.name).layoutPriority(1)
                        if case .status(let status)? = state {
                            Text(status.headText).modifier(Quiet()).truncationMode(.middle)
                        }
                    }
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

/// How many projects need attention, for a heading that's folded away.
private struct NotSyncedCount: View {
    let projects: [Project]

    @Environment(GitMonitor.self) private var git

    var body: some View {
        let count = projects.count { git.state(of: $0)?.marks().contains(where: \.needsAttention) ?? false }
        if count > 0 {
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
