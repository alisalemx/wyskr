import SwiftUI
import WyskrCore

/// The window's menu for adding projects, one at a time or as a parent folder, and for removing a parent folder.
struct AddMenu: View {
    private enum Choice {
        case projects, parentFolder
    }

    @Environment(ProjectStore.self) private var store
    @State private var choice = Choice.projects
    @State private var isChoosing = false

    var body: some View {
        Menu("Add Projects", systemImage: "plus") {
            Button("Add Project…") { choose(.projects) }
            Button("Add Parent Folder…") { choose(.parentFolder) }

            if !store.parentFolders.isEmpty {
                Section("Parent Folders") {
                    ForEach(store.parentFolders) { parent in
                        Button("Remove “\(parent.displayPath)”") {
                            Task { await store.removeParentFolder(parent) }
                        }
                    }
                }
            }
        }
        .help("Add projects")
        .fileImporter(
            isPresented: $isChoosing,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: choice == .projects
        ) { result in
            guard case .success(let folders) = result else { return }
            switch choice {
            case .projects:
                store.add(folders)
            case .parentFolder:
                guard let folder = folders.first else { return }
                Task { await store.addParentFolder(folder) }
            }
        }
        .fileDialogMessage(
            choice == .projects
                ? "Choose one or more project folders."
                : "Choose a folder that holds your projects. Wyskr shows every Git project directly inside it.")
        .fileDialogConfirmationLabel("Add")
    }

    private func choose(_ choice: Choice) {
        self.choice = choice
        isChoosing = true
    }
}
