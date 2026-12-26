import SwiftUI
import WyskrCore

/// The **+** button. It opens the folder dialog right away, because Wyskr works out what was picked.
struct AddButton: View {
    @Environment(ProjectStore.self) private var store
    @Environment(\.closePanel) private var closePanel

    var body: some View {
        Button("Add projects…", systemImage: "plus") {
            closePanel?()
            FolderChooser.addProjects(to: store)
        }
        .help("Add projects")
    }
}
