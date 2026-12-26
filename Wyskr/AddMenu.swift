import SwiftUI
import WyskrCore

/// The menu for adding projects, one at a time or as a parent folder, and for removing a parent folder.
struct AddMenu: View {
    @Environment(ProjectStore.self) private var store
    @Environment(\.ask) private var ask
    @Environment(\.closePanel) private var closePanel

    var body: some View {
        Menu("Add Projects", systemImage: "plus") {
            Button("Add Project…") { closePanel?(); FolderChooser.addProjects(to: store) }
            Button("Add Parent Folder…") { closePanel?(); FolderChooser.addParentFolder(to: store) }

            if !store.parentFolders.isEmpty {
                Section("Parent Folders") {
                    ForEach(store.parentFolders) { parent in
                        Button("Remove “\(parent.displayPath)”…") { ask(.removeParentFolder(parent)) }
                    }
                }
            }
        }
        .help("Add projects")
    }
}
