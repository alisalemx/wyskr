import SwiftUI
import WyskrCore

extension ProjectGroup {
    @MainActor func title(in store: ProjectStore) -> String {
        switch self {
        case .closed: "Closed by itself"
        case .running: "Running"
        case .pinned: "Pinned"
        case .idle: "Not running"
        case .changes: "Uncommitted changes"
        case .pushOrPull: "Commits to push or pull"
        case .noRemoteBranch: "No remote branch"
        case .unsure: "Can’t tell if synced"
        case .synced: "Synced"
        case .notGit: "Not a Git project"
        case .reading: "Reading Git…"
        case .folder(let folder): store.title(of: folder)
        case .unwatched: "Not in a watched folder"
        }
    }
}

/// A group's heading. "Pinned" and "Not running" wait until Wyskr has looked, because a server may be running.
struct GroupTitle: View {
    let kind: ProjectGroup
    let projects: [Project]

    @Environment(ProjectStore.self) private var store
    @Environment(ServerMonitor.self) private var servers
    @Environment(\.arrangement) private var arrangement

    var body: some View {
        let title = kind.title(in: store)
        if projects.isEmpty {
            TextPlaceholder(text: "Looking for projects…", width: 80)
        } else if kind == .reading {
            TextPlaceholder(text: title, width: 80)
        } else if arrangement.grouping == .activity, [.pinned, .idle].contains(kind), !projects.contains(where: servers.hasLooked) {
            // Only one of the two says what Wyskr is waiting for.
            TextPlaceholder(text: kind == .pinned ? title : "Looking for servers…", width: kind == .pinned ? 50 : 80)
        } else if case .folder(let folder) = kind {
            // A path's end says the most, and so do both ends of a long name.
            Text(title).lineLimit(1).truncationMode(.middle).help(folder.path)
        } else {
            Text(title)
        }
    }
}

extension EnvironmentValues {
    /// Where every project goes in the panel or the window.
    @Entry var arrangement = ProjectArrangement()
}

/// Whether the pointer is over the list, for the panel or the window around it.
private struct IsPointerOverList: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension View {
    /// Puts the projects in the groups picked in Settings, for every list inside.
    func arrangesProjects() -> some View { modifier(ArrangesProjects()) }

    /// Keeps projects in place while the pointer is over the view, so a row never moves away
    /// from a click.
    func holdsProjectsUnderPointer() -> some View { modifier(HoldsProjects()) }
}

private struct HoldsProjects: ViewModifier {
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .onHover { isHovered = $0 }
            // The panel can close under the pointer.
            .onDisappear { isHovered = false }
            .preference(key: IsPointerOverList.self, value: isHovered)
    }
}

private struct ArrangesProjects: ViewModifier {
    @Environment(AppSettings.self) private var settings
    @Environment(ProjectStore.self) private var store
    @Environment(GitMonitor.self) private var git
    @Environment(ServerMonitor.self) private var servers
    @Environment(ServerRunner.self) private var runner
    @Environment(\.loadingPhase) private var phase

    /// What the list showed when the pointer came over it.
    @State private var held: ProjectArrangement?
    @State private var now = Date.now

    func body(content: Content) -> some View {
        let isReady = git.hasReadAll && store.projects.contains(where: servers.hasLooked) || phase == .slow
        let latest = runner.arrangement(of: store.projects, by: settings.grouping, isReady: isReady, now: now, state: git.state)
        let shown = held.map(latest.holding) ?? latest
        content
            .environment(\.arrangement, shown)
            .onPreferenceChange(IsPointerOverList.self) { held = $0 ? shown : nil }
            // Projects that were read after the pointer came stay where they went too.
            .onChange(of: shown) { if held != nil { held = shown } }
            // A project stops counting as synced a day after its last fetch, even when nothing else changes.
            .task(id: settings.grouping) {
                while settings.grouping == .gitStatus, !Task.isCancelled {
                    now = .now
                    try? await Task.sleep(for: .seconds(60))
                }
            }
    }
}

extension View {
    /// Looks for new projects and reads their Git status again and again while the view is on screen.
    func keepsProjectsCurrent() -> some View { modifier(KeepsProjectsCurrent()) }
}

private struct KeepsProjectsCurrent: ViewModifier {
    @Environment(ProjectStore.self) private var store
    @Environment(GitMonitor.self) private var git
    @Environment(ServerMonitor.self) private var servers

    func body(content: Content) -> some View {
        content
            .arrangesProjects()
            .tracksLoading()
            .task {
                while !Task.isCancelled {
                    await store.refresh()
                    try? await Task.sleep(for: .seconds(5))
                }
            }
            .task(id: store.projects) { await git.watch(store.projects) }
            // Right away, because a new project's servers would otherwise be unknown until the next look.
            .task(id: store.projects) { await servers.look() }
    }
}

/// A project's name. A small grey pin follows it where the heading doesn't already say that the project is pinned.
struct ProjectName: View {
    let project: Project

    @Environment(ProjectStore.self) private var store
    @Environment(\.arrangement) private var arrangement

    var body: some View {
        if store.isPinned(project), arrangement.group(of: project) != .pinned {
            // Part of the text, so a long name is shortened before the pin.
            Text("\(project.name) \(pin)")
        } else {
            Text(project.name)
        }
    }

    private var pin: Text {
        Text(Image(systemName: "pin.fill")).font(.caption2).foregroundStyle(.secondary).accessibilityLabel("Pinned")
    }
}

/// Pins or unpins a project, in its Control-click menu.
struct PinButton: View {
    let project: Project

    @Environment(ProjectStore.self) private var store

    var body: some View {
        let isPinned = store.isPinned(project)
        Button(isPinned ? "Unpin project" : "Pin project") { store.setPinned(!isPinned, for: project) }
    }
}

/// How to take a project off the list, for its Control-click menu. One found in a parent folder leaves with that folder.
struct RemoveProjectMenu: View {
    let project: Project

    @Environment(ProjectStore.self) private var store

    var body: some View {
        if store.canRemove(project) {
            // Apart from the other items, so nobody removes a project by accident.
            Divider()
            Button("Remove from Wyskr") { store.remove(project) }
        }
        if let parent = store.parentFolder(of: project) {
            RemoveParentFolderSection(parent: parent)
        }
    }
}

/// Removes a watched folder, from the menu of the projects that were found in it.
struct RemoveParentFolderSection: View {
    let parent: ParentFolder
    /// Says how many projects leave with the folder, because that can be more than the selected ones.
    var saysHowMany = false

    @Environment(ProjectStore.self) private var store
    @Environment(\.ask) private var ask

    var body: some View {
        let count = store.projectsLeaving(with: parent).count
        let also = saysHowMany ? count == 1 ? " and its project" : " and its \(count) projects" : ""
        Section("Found in \(parent.displayPath)") {
            Button("Remove “\(parent.displayPath)”\(also)…") { ask(.removeParentFolder(parent)) }
        }
    }
}

/// What the panel and the window show when there's nothing to list.
struct NoProjects: View {
    @Environment(ProjectStore.self) private var store
    @Environment(\.closePanel) private var closePanel

    var body: some View {
        VStack(spacing: 8) {
            Image(.menuBarAsleep)
                .resizable()
                .frame(width: 56, height: 56)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(store.parentFolders.isEmpty ? "No projects yet" : "No Git projects found")
                .font(.headline)
            Group {
                if store.parentFolders.isEmpty {
                    Text("Add one project, or a folder that holds several. Wyskr finds the Git projects inside.")
                } else {
                    Text(store.parentFolders.map(\.displayPath), format: .list(type: .and))
                }
            }
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            // The panel would cut it off after one line.
            .fixedSize(horizontal: false, vertical: true)
            Button("Add projects…") { closePanel?(); FolderChooser.addProjects(to: store) }
                .buttonStyle(.borderedProminent)
                .padding(.top, 8)
        }
        .padding(24)
        .frame(maxWidth: 340)
    }
}
