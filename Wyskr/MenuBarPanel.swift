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

            if !store.projects.isEmpty {
                ScrollView {
                    list.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                // As tall as the list until it reaches the bottom of the screen.
                .frame(height: min(max(listHeight, 1), maxHeight))
            } else if store.hasSearched {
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
            ForEach(runner.groups(of: store.projects), id: \.activity) { group in
                if group.activity != runner.groups(of: store.projects).first?.activity { PanelDivider() }
                if group.activity == .idle {
                    Button { showsIdle.toggle() } label: {
                        HStack {
                            heading(group.activity.title)
                            Spacer()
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
                    heading(group.activity.title)
                        .padding(.horizontal, MenuBarPanel.inset)
                        .padding(.top, 8)
                    ForEach(group.projects) { project in
                        if project != group.projects.first { PanelDivider() }
                        ActiveProject(project: project)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func heading(_ title: String) -> some View {
        Text(title)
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
                ServerRow(item: item, project: project) { ask(.output($0)) }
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
                        ProjectTitle(project: project, note: "\(items.count) servers")
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
                if isOpen {
                    ForEach(items) { item in
                        ServerRow(item: item, project: project) { ask(.output($0)) }
                    }
                    .padding(.leading, 34)
                }
            } else {
                HStack(spacing: 8) {
                    if case .ready(let command)? = items.first {
                        StartButton(command: command, project: project)
                    } else {
                        RoundIcon(systemName: "folder")
                    }
                    ProjectTitle(project: project, note: items.isEmpty ? "No servers" : nil)
                }
            }
        }
        .padding(.horizontal, MenuBarPanel.inset)
        .padding(.vertical, 4)
        .contentShape(.rect)
        .contextMenu { RemoveProjectMenu(project: project) }
    }
}

/// A project's name with its Git status in one line under it.
private struct ProjectTitle: View {
    let project: Project
    var note: String?

    @Environment(GitMonitor.self) private var git

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack {
                Text(project.name)
                if let note {
                    Spacer(minLength: 8)
                    Text(note).foregroundStyle(.secondary)
                }
            }
            // Redraws every minute, so "5m ago" stays true.
            TimelineView(.everyMinute) { _ in status }
                .font(.subheadline)
                .fontWeight(.regular)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .help(project.path)
    }

    @ViewBuilder private var status: some View {
        if case .status(let status)? = git.state(of: project) {
            // Shorter words when the line is full. After that the branch name gives way, never the numbers.
            ViewThatFits(in: .horizontal) {
                status.line(remote: status.remoteText)
                status.line(remote: status.shortRemoteText)
                HStack(spacing: 0) {
                    Text(status.headText).truncationMode(.middle)
                    Text(" · ")
                    status.line(remote: status.shortRemoteText, branch: false).layoutPriority(1)
                }
            }
        } else {
            Text(git.state(of: project)?.summary ?? "Reading Git…")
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
