import AppKit
import SwiftUI
import Testing
@testable import WyskrCore

/// The browsers of a made-up Mac, and what was opened in each.
@MainActor
private final class FakeMac {
    var installed: [Browser]
    var opened: [(url: URL, browser: Browser?)] = []

    init(installed: [Browser]) { self.installed = installed }
}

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

    @Test func everyPlaceOffersANewerVersion() async throws {
        // Never asks GitHub, because the answer is already there and isn't a day old.
        let defaults = try #require(UserDefaults(suiteName: folder.appending(path: ".update-settings").path))
        defaults.set(true, forKey: AppSettings.checksForUpdatesKey)
        defaults.set("999.0.0", forKey: UpdateMonitor.latestKey)
        defaults.set(Date.now, forKey: UpdateMonitor.lastAnswerKey)
        let updated = AppModel(defaults: defaults, version: "0.1.0")
        await updated.store.addParentFolder(folder)

        let places: [(HiddenWindow, String)] = [
            (HiddenWindow(updated.panel, size: .init(width: 360, height: 620)), "the panel"),
            (HiddenWindow(updated.window), "the window"),
            (HiddenWindow(updated.settingsWindow, size: .init(width: 420, height: 600)), "Settings"),
        ]
        for (window, name) in places {
            #expect(await eventually { window.shows("Get Wyskr 999.0.0") }, "\(name)")
        }
        let icon = HiddenWindow(updated.menuBarIcon, size: .init(width: 40, height: 40))
        try #require(await eventually { updated.rightClickMenu.menu != nil })
        let menu = try #require(updated.rightClickMenu.menu)
        menu.update()
        #expect(menu.items.map(\.title) == ["Get Wyskr 999.0.0", "Open Wyskr", "Settings…", "Quit"])

        updated.settings.checksForUpdates = false
        for (window, name) in places {
            #expect(await eventually { !window.shows("Get Wyskr") }, "\(name)")
        }
        #expect(await eventually { menu.update(); return menu.items.count == 3 })
        (places.map(\.0) + [icon]).forEach { $0.close() }
    }

    @Test func addressesOpenInThePickedBrowser() async throws {
        let alpha = try project("alpha")
        let chosen = Browser(id: "com.example.chosen", name: "Chosen"), standard = Browser(id: "com.example.default", name: "Standard")
        let mac = FakeMac(installed: [chosen, standard])
        // Never opens a real browser.
        let browsers = Browsers(standard: { standard }, installed: { mac.installed }, open: { mac.opened.append(($0, $1)) })
        let address = ServerAddress(host: "localhost", port: 5999)
        let server = DevServer(id: .init(pid: 1, started: 1), program: "node", folder: alpha.path, addresses: [address], script: nil)
        let row = ServerRow(item: .outside(OutsideRun(script: nil, servers: [server])), project: alpha) { _ in }
        let window = HiddenWindow(row.environment(\.browsers, browsers).reads(model), size: .init(width: 400, height: 60))
        defer { window.close() }

        try #require(await window.press(address.text, role: .link))
        model.settings.browser = chosen
        try #require(await window.press(address.text, role: .link))
        mac.installed = [standard]
        try #require(await window.press(address.text, role: .link))
        #expect(mac.opened.map(\.browser) == [nil, chosen, nil], "The default, the picked one, and the default again once that's gone")
        #expect(mac.opened.allSatisfy { $0.url == address.url })

        let settings = HiddenWindow(model.settingsWindow.environment(\.browsers, browsers), size: .init(width: 420, height: 500))
        defer { settings.close() }
        #expect(await eventually { settings.shows("Chosen isn’t on this Mac, so they open in Standard.") })
        #expect(model.settings.browser == chosen, "It works again once it's back")
        model.settings.browser = nil
        #expect(await eventually { settings.shows("Default (Standard)") && !settings.shows("isn’t on this Mac") })
    }

    @Test func listsOnlyBrowsersForPeople() {
        #expect(Browsers.isForPeople(URL(filePath: "/Applications/Safari.app")))
        #expect(Browsers.isForPeople(URL(filePath: "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app")))
        for path in ["/Users/example/.cache/puppeteer/Chrome.app", "/Users/example/Library/Caches/ms-playwright/Playwright.app", "/Users/example/.Trash/Firefox.app"] {
            #expect(!Browsers.isForPeople(URL(filePath: path)), "\(path)")
        }
    }

    @Test func onlySomeClicksAreForTheMenu() {
        #expect(RightClickMenu.isForMenu(buttons: 2, keys: []))
        #expect(RightClickMenu.isForMenu(buttons: 1, keys: .control))
        #expect(!RightClickMenu.isForMenu(buttons: 1, keys: []))
        #expect(!RightClickMenu.isForMenu(buttons: 1, keys: .command))
        #expect(!RightClickMenu.isForMenu(buttons: 0, keys: [.control, .option]), "VoiceOver's press opens the panel")
    }
}
