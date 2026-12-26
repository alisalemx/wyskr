import SwiftUI
import WyskrCore

extension ProjectGroup {
    var title: String {
        switch self {
        case .closed: "Closed by itself"
        case .running: "Running"
        case .pinned: "Pinned"
        case .idle: "Not running"
        }
    }
}

/// A group's heading. "Pinned" and "Not running" wait until Wyskr has looked, because a server may be running.
struct GroupTitle: View {
    let kind: ProjectGroup
    let projects: [Project]

    @Environment(ServerMonitor.self) private var servers

    var body: some View {
        if projects.isEmpty {
            TextPlaceholder(text: "Looking for projects…", width: 80)
        } else if [.pinned, .idle].contains(kind), !projects.contains(where: servers.hasLooked) {
            // Only one of the two says what Wyskr is waiting for.
            TextPlaceholder(text: kind == .pinned ? kind.title : "Looking for servers…", width: kind == .pinned ? 50 : 80)
        } else {
            Text(kind.title)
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
    @Environment(ServerRunner.self) private var runner

    var body: some View {
        if store.isPinned(project), runner.group(of: project) != .pinned {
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
    @Environment(\.ask) private var ask

    var body: some View {
        if store.canRemove(project) {
            // Apart from the other items, so nobody removes a project by accident.
            Divider()
            Button("Remove from Wyskr") { store.remove(project) }
        }
        if let parent = store.parentFolder(of: project) {
            Section("Found in \(parent.displayPath)") {
                Button("Remove “\(parent.displayPath)”…") { ask(.removeParentFolder(parent)) }
            }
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
