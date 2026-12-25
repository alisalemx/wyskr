import SwiftUI
import WyskrCore

/// The list of projects, shared by the panel and the window so they always show the same one.
struct ProjectList: View {
    @Environment(ProjectStore.self) private var store

    var body: some View {
        if store.projects.isEmpty {
            ContentUnavailableView("No projects yet", systemImage: "folder")
        } else {
            List(store.projects) { project in
                HStack {
                    VStack(alignment: .leading) {
                        Text(project.name)
                        Text((project.path as NSString).abbreviatingWithTildeInPath)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .truncationMode(.middle)
                    }
                    .lineLimit(1)
                    .help(project.path)
                    .accessibilityElement(children: .combine)
                    Spacer()
                    ServerAddresses(project: project)
                }
            }
        }
    }
}

#Preview {
    ProjectList()
        .environment(ProjectStore())
        .environment(ServerMonitor(store: ProjectStore()))
}
