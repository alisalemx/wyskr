import SwiftUI
import WyskrCore

/// The list of projects, shared by the panel and the window so they always show the same one.
struct ProjectList: View {
    @Environment(ProjectStore.self) private var store
    @Environment(GitMonitor.self) private var git

    var body: some View {
        content
            // Looks again every few seconds while it's on screen, so new projects show up by themselves.
            .task {
                while !Task.isCancelled {
                    await store.refresh()
                    try? await Task.sleep(for: .seconds(5))
                }
            }
    }

    @ViewBuilder private var content: some View {
        if !store.projects.isEmpty {
            List(store.projects) { project in
                ProjectRow(project: project)
            }
            .task(id: store.projects) { await git.watch(store.projects) }
        } else if !store.hasSearched {
            Color.clear
        } else if store.parentFolders.isEmpty {
            ContentUnavailableView("No projects yet", systemImage: "folder")
        } else {
            ContentUnavailableView(
                "No Git projects found",
                systemImage: "folder",
                description: Text(store.parentFolders.map(\.displayPath), format: .list(type: .and)))
        }
    }
}

private struct ProjectRow: View {
    let project: Project
    @Environment(ProjectStore.self) private var store

    var body: some View {
        VStack(alignment: .leading) {
            VStack(alignment: .leading) {
                Text(project.name)
                    .font(.headline)
                Text(project.displayPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .truncationMode(.middle)
                GitStatusLabel(project: project)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            // After combining, so VoiceOver reads the path once and not once for each line.
            .help(project.path)
            ServerControls(project: project)
        }
        .contextMenu {
            if store.canRemove(project) {
                Button("Remove from Wyskr") { store.remove(project) }
            }
        }
    }
}

#Preview {
    ProjectList()
        .environment(ProjectStore())
        .environment(GitMonitor())
        .environment(ServerMonitor(store: ProjectStore()))
        .environment(ServerRunner(monitor: ServerMonitor(store: ProjectStore())))
}
