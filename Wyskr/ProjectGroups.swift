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

extension GitStatus {
    /// The status in one line, with what needs attention darker than the rest.
    func line(remote: String, branch: Bool = true) -> Text {
        let parts = [
            branch ? Text(headText) : nil,
            Text(changesText).foregroundStyle(changes > 0 ? .primary : .secondary),
            Text(remote).foregroundStyle(isEven ? .secondary : .primary),
            fetchText(short: true).map { Text($0) },
        ].compactMap(\.self)
        return parts.dropFirst().reduce(parts[0]) { Text("\($0) · \($1)") }
    }

    /// Whether there's nothing to push or pull, as of the last fetch.
    var isEven: Bool {
        if case .compared(_, let ahead, let behind) = remote { ahead + behind == 0 } else { true }
    }
}

extension View {
    /// Looks for new projects and reads their Git status again and again while the view is on screen.
    func keepsProjectsCurrent() -> some View { modifier(KeepsProjectsCurrent()) }
}

private struct KeepsProjectsCurrent: ViewModifier {
    @Environment(ProjectStore.self) private var store
    @Environment(GitMonitor.self) private var git

    func body(content: Content) -> some View {
        content
            .task {
                while !Task.isCancelled {
                    await store.refresh()
                    try? await Task.sleep(for: .seconds(5))
                }
            }
            .task(id: store.projects) { await git.watch(store.projects) }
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
