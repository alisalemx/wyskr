import SwiftUI
import WyskrCore

/// The Control-click menu of several projects. It has what one project's menu has, where that makes sense for several.
struct SelectionMenu: View {
    let projects: [Project]

    @Environment(ProjectStore.self) private var store
    @Environment(\.ask) private var ask

    var body: some View {
        PinSelectionButtons(projects: projects)
        StopSelectionButton(projects: projects)
        let removable = store.removable(of: projects)
        if !removable.isEmpty {
            Divider()
            if removable.count == 1 {
                Button("Remove “\(removable[0].name)” from Wyskr") { store.remove(removable) }
            } else {
                Button("Remove \(removable.count) projects from Wyskr…") { ask(.remove(removable)) }
            }
        }
        ForEach(store.parentFolders.filter { projects.compactMap(store.parentFolder).contains($0) }) { parent in
            RemoveParentFolderSection(parent: parent, saysHowMany: true)
        }
    }
}

/// Pins the ones that aren't pinned, and unpins the ones that are. Each button says how many it's about.
private struct PinSelectionButtons: View {
    let projects: [Project]

    @Environment(ProjectStore.self) private var store

    var body: some View {
        let pinned = projects.filter(store.isPinned), others = projects.filter { !store.isPinned($0) }
        if !others.isEmpty {
            Button(others.count == 1 ? "Pin 1 project" : "Pin \(others.count) projects") { store.setPinned(true, for: others) }
        }
        if !pinned.isEmpty {
            Button(pinned.count == 1 ? "Unpin 1 project" : "Unpin \(pinned.count) projects") { store.setPinned(false, for: pinned) }
        }
    }
}

/// Stops every server in the projects. It asks first when Wyskr didn't start all of them, like the button for one server does.
private struct StopSelectionButton: View {
    let projects: [Project]

    @Environment(ServerRunner.self) private var runner
    @Environment(\.ask) private var ask

    var body: some View {
        let servers = runner.serversToStop(in: projects)
        if servers.count > 0 {
            let title = servers.count == 1 ? "Stop 1 server" : "Stop \(servers.count) servers"
            if servers.outside.isEmpty {
                Button(title) { ask.stop(servers, with: runner) }
            } else {
                Button(title + "…") {
                    if servers.count == 1 { ask(.stop(servers.outside[0].run, servers.outside[0].project)) } else { ask(.stopSeveral(servers)) }
                }
            }
        }
    }
}

/// Takes the place of a project's details while several are selected.
struct SelectionDetail: View {
    let projects: [Project]

    var body: some View {
        VStack(spacing: 16) {
            Text("\(projects.count) projects selected").font(.title2).foregroundStyle(.secondary)
            // Under each other when the window is too narrow for one line.
            ViewThatFits(in: .horizontal) {
                HStack { buttons }
                VStack { buttons }.buttonSizing(.flexible).fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Wyskr")
        .navigationSubtitle("")
    }

    /// Removing them is only in the menu, away from these, so nobody does it by accident.
    @ViewBuilder private var buttons: some View {
        PinSelectionButtons(projects: projects)
        StopSelectionButton(projects: projects)
    }
}
