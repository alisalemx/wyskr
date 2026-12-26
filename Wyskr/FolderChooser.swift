import AppKit
import SwiftUI
import WyskrCore

extension EnvironmentValues {
    /// Closes the menu bar panel. Call it before opening another window or dialog, because the panel floats above them.
    /// Nothing in the window.
    @Entry var closePanel: DismissAction?
}

/// The dialog for picking folders. It doesn't belong to a view, because the menu bar panel is closed while it's open.
@MainActor
enum FolderChooser {
    static func addProjects(to store: ProjectStore) {
        choose(message: "Choose one or more project folders.", several: true) { store.add($0) }
    }

    static func addParentFolder(to store: ProjectStore) {
        choose(
            message: "Choose a folder that holds your projects. Wyskr shows every Git project directly inside it.", several: false
        ) { folders in
            guard let folder = folders.first else { return }
            Task { await store.addParentFolder(folder) }
        }
    }

    private static func choose(message: String, several: Bool, then use: @escaping @MainActor ([URL]) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = several
        panel.message = message
        panel.prompt = "Add"
        NSApp.activate()
        panel.begin { response in
            guard response == .OK else { return }
            MainActor.assumeIsolated { use(panel.urls) }
        }
    }
}
