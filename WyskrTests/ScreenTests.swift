import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing
@testable import WyskrCore

/// Opens the real screens with throwaway projects and settings. A screen that can't find what it reads crashes the tests.
@MainActor
@Suite(.serialized)
final class ScreenTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "WyskrTests-\(UUID().uuidString)")
    private let model: AppModel

    init() async throws {
        for name in ["alpha", "beta", "gamma"] {
            let project = folder.appending(path: name)
            try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
            for arguments in [["init", "-q", "-b", "main"], ["-c", "user.name=Example", "-c", "user.email=example@example.com", "commit", "-q", "--allow-empty", "-m", "Work"]] {
                let git = Process()
                git.executableURL = URL(filePath: "/usr/bin/git")
                git.arguments = ["-C", project.path] + arguments
                try git.run()
                git.waitUntilExit()
            }
        }
        // A full path keeps the settings file in the test's folder. A plain name would leave one behind in ~/Library/Preferences.
        model = AppModel(defaults: try #require(UserDefaults(suiteName: folder.appending(path: ".settings").path)))
        await model.store.addParentFolder(folder)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func project(_ name: String) throws -> Project {
        try #require(model.store.projects.first { $0.name == name })
    }

    /// A server that closed by itself with an error.
    private func closedServer(in project: Project) async throws -> ServerRun {
        model.store.setStartCommand("printf 'made-up %s' error; exit 3", for: project)
        await model.servers.look()
        let command = try #require(model.servers.commands(in: project).first)
        #expect(model.runner.start(command.id, in: project, approving: command) == .started)
        let run = try #require(model.runner.run(of: command.id))
        try #require(await eventually { run.hasEnded })
        return run
    }

    @Test func removingAWatchedFolderInSettings() async throws {
        let window = HiddenWindow(model.settingsWindow, size: .init(width: 420, height: 500))
        defer { window.close() }
        try #require(await window.press("Remove"))
        try #require(await eventually { window.window.attachedSheet != nil && window.shows("Wyskr stops showing the 3 projects") })
        #expect(window.window.attachedSheet?.alphaValue == 0, "The tests never show anything on screen")
        try #require(await window.press("Remove folder"))
        try #require(await eventually { self.model.store.parentFolders.isEmpty && self.model.store.projects.isEmpty })
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "alpha").path))
    }

    @Test func everyQuestionOpens() async throws {
        let alpha = try project("alpha"), beta = try project("beta")
        let run = try await closedServer(in: alpha)
        let outside = OutsideRun(script: nil, servers: [DevServer(id: .init(pid: 1, started: 1), program: "node", folder: beta.path, addresses: [], script: nil)])
        let several = ServersToStop(own: [run], outside: [.init(run: outside, project: beta)])
        let parent = try #require(model.store.parentFolders.first)
        let questions: [(Question, String)] = [
            (.approve(run.command, alpha), "Start alpha?"),
            (.startCommand(alpha), "Start command for alpha"),
            (.stop(outside, beta), "Stop node?"),
            (.stopSeveral(several), "Stop 2 servers?"),
            (.closed(run), "closed with error 3"),
            (.problem(title: "A problem", detail: "Its detail"), "Its detail"),
            (.remove([alpha, beta]), "Remove 2 projects?"),
            (.removeParentFolder(parent), "Remove folder"),
        ]
        for (question, words) in questions {
            let window = HiddenWindow(QuestionView(question: question).frame(width: 400).reads(model), size: .init(width: 400, height: 500))
            try #require(await eventually { window.shows(words) }, "\(words)")
            window.close()
        }
    }

    @Test func thePanelLeavesOutputThatWasCleared() async throws {
        let run = try await closedServer(in: try project("alpha"))
        let window = HiddenWindow(model.panel, size: .init(width: 360, height: 620))
        defer { window.close() }
        try #require(await window.press("Closed, see why"))
        try #require(await eventually { window.shows("made-up error") && !window.shows("Open Wyskr") })
        model.runner.dismiss(run)
        try #require(await eventually { window.shows("Open Wyskr") && !window.shows("made-up error") })
    }

    @Test func theIconHasARightClickMenu() async throws {
        let window = HiddenWindow(model.menuBarIcon, size: .init(width: 40, height: 40))
        defer { window.close() }
        try #require(await eventually { self.model.rightClickMenu.menu != nil })
        let menu = try #require(model.rightClickMenu.menu)
        menu.update()
        #expect(menu.items.map(\.title) == ["Open Wyskr", "Settings…", "Quit"])
    }

    @Test func onlySomeClicksAreForTheMenu() {
        #expect(RightClickMenu.isForMenu(buttons: 2, keys: []))
        #expect(RightClickMenu.isForMenu(buttons: 1, keys: .control))
        #expect(!RightClickMenu.isForMenu(buttons: 1, keys: []))
        #expect(!RightClickMenu.isForMenu(buttons: 1, keys: .command))
        #expect(!RightClickMenu.isForMenu(buttons: 0, keys: [.control, .option]), "VoiceOver's press opens the panel")
    }

    @Test func settingsRecordsThePanelShortcut() async throws {
        let window = HiddenWindow(model.settingsWindow, size: .init(width: 420, height: 600))
        defer { window.close() }
        func press(_ key: Int, _ modifiers: NSEvent.ModifierFlags) throws {
            NSApp.sendEvent(try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: window.window.windowNumber,
                                                          context: nil, characters: "w", charactersIgnoringModifiers: "w", isARepeat: false, keyCode: UInt16(key))))
        }
        try #require(await window.press("Set shortcut…"))
        try #require(await eventually { window.shows("Press keys…") })
        try press(kVK_ANSI_W, .command)
        try #require(await eventually { window.shows("⌘W needs two of") })
        try press(kVK_ANSI_Q, [.command, .control])
        try #require(await eventually { window.shows("macOS already uses ⌃⌘Q") })
        #expect(model.settings.panelShortcut == nil)
        try press(kVK_F20, [.command, .control, .option, .shift])
        try #require(await eventually { window.shows("Control-Option-Shift-Command-F20") })
        #expect(model.settings.panelShortcut == PanelShortcut(key: kVK_F20, modifiers: [.command, .control, .option, .shift]))

        try #require(await window.press("Change shortcut, Control-Option-Shift-Command-F20"))
        try #require(await eventually { window.shows("Press keys…") })
        try press(kVK_Escape, [])
        try #require(await eventually { !window.shows("Press keys…") })
        #expect(model.settings.panelShortcut != nil, "Escape keeps the shortcut that was there")
        try #require(await window.press("Remove shortcut"))
        try #require(await eventually { window.shows("Set shortcut…") && self.model.settings.panelShortcut == nil })
    }
}
