import AppKit
import SwiftUI
import WyskrCore

extension EnvironmentValues {
    /// Closes the menu bar panel. Call it before opening another window or dialog, because the panel floats above them.
    /// Nothing in the window.
    @Entry var closePanel: DismissAction?
}

/// The dialog for picking folders, and what it says afterwards. Neither belongs to a view, because the menu bar panel is
/// closed while they're open.
@MainActor
enum FolderChooser {
    static func addProjects(to store: ProjectStore) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = "Choose a project, or a folder that holds your projects."
        panel.prompt = "Add"
        NSApp.activate()
        panel.begin { response in
            guard response == .OK else { return }
            MainActor.assumeIsolated {
                add(panel.urls, to: store)
            }
        }
    }

    /// Adds folders that were picked or dropped, and says what was found.
    static func add(_ folders: [URL], to store: ProjectStore) {
        Task { report(await store.addWhatever(isIn: folders), to: store) }
    }

    /// Says what was found, unless the list already does.
    private static func report(_ result: AddResult, to store: ProjectStore) {
        guard !result.speaksForItself else { return }
        // Outside the task, because an open alert would hold up everything else on the main thread, like reading a server's output.
        RunLoop.main.perform {
            MainActor.assumeIsolated {
                NSApp.activate()
                if alert(for: result).runModal() == .alertSecondButtonReturn, let offer = result.offer {
                    accept(offer, to: store)
                }
            }
        }
    }

    static func alert(for result: AddResult) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = result.title
        alert.informativeText = result.details.joined(separator: "\n\n")
        alert.addButton(withTitle: "Done")
        switch result.offer {
        case .projectsInside(_, let count): alert.addButton(withTitle: count == 1 ? "Add that project too" : "Add those projects too")
        case .emptyFolders(let folders): alert.addButton(withTitle: folders.count == 1 ? "Add as project" : "Add as projects")
        case nil: break
        }
        return alert
    }

    private static func accept(_ offer: AddResult.Offer, to store: ProjectStore) {
        switch offer {
        case .projectsInside(let folders, _): Task { for folder in folders { await store.addParentFolder(folder.folder) } }
        case .emptyFolders(let folders): store.add(folders.map(\.folder))
        }
    }
}
