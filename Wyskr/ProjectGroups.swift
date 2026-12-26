import SwiftUI
import WyskrCore

extension ProjectActivity {
    var title: String {
        switch self {
        case .closed: "Closed by itself"
        case .running: "Running"
        case .idle: "Not running"
        }
    }
}

extension ServerRunner {
    /// The projects under their headings, without the headings that have none.
    func groups(of projects: [Project]) -> [(activity: ProjectActivity, projects: [Project])] {
        let groups = Dictionary(grouping: projects, by: activity)
        return ProjectActivity.allCases.compactMap { activity in groups[activity].map { (activity, $0) } }
    }
}

/// A group's heading. "Not running" waits until Wyskr has looked, because a server may be running.
struct GroupTitle: View {
    let activity: ProjectActivity
    let projects: [Project]

    @Environment(ServerMonitor.self) private var servers

    var body: some View {
        if projects.isEmpty {
            TextPlaceholder(text: "Looking for projects…", width: 80)
        } else if activity == .idle, !projects.contains(where: servers.hasLooked) {
            TextPlaceholder(text: "Looking for servers…", width: 80)
        } else {
            Text(activity.title)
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

/// How to take a project off the list, for its Control-click menu. One found in a parent folder leaves with that folder.
struct RemoveProjectMenu: View {
    let project: Project

    @Environment(ProjectStore.self) private var store
    @Environment(\.ask) private var ask

    var body: some View {
        if store.canRemove(project) {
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
                    Text("Add a parent folder to show every Git project in it, or add projects one at a time.")
                } else {
                    Text(store.parentFolders.map(\.displayPath), format: .list(type: .and))
                }
            }
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            HStack {
                Button("Add project…") { closePanel?(); FolderChooser.addProjects(to: store) }
                Button("Add parent folder…") { closePanel?(); FolderChooser.addParentFolder(to: store) }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.top, 8)
        }
        .padding(24)
        .frame(maxWidth: 340)
    }
}
