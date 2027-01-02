import AppKit
import Carbon.HIToolbox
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
    private let folder = FileManager.default.temporaryDirectory.appending(path: "WyskrTests.\(UUID().uuidString)")
    private let model: AppModel
    private let notifications = TestNotifications()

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
        model = AppModel(defaults: try #require(UserDefaults(suiteName: folder.appending(path: ".settings").path)), notifications: notifications)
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

    @Test func foldersAreHeadingsAndFoldAwayInThePanel() async throws {
        let site = folder.appending(path: ".apart/site")
        try FileManager.default.createDirectory(at: site, withIntermediateDirectories: true)
        model.store.add([site])
        let panel = HiddenWindow(model.panel, size: .init(width: 360, height: 620))
        defer { panel.close() }
        try #require(await eventually { panel.shows("Not running") && !panel.shows("Not in a watched folder") })
        model.settings.grouping = .folder
        try #require(await eventually { panel.shows(self.folder.lastPathComponent) && panel.shows("Not in a watched folder") && !panel.shows("Not running") })
        try #require(await panel.press(folder.lastPathComponent))
        try #require(await eventually { !panel.shows("alpha") && panel.shows("site") })
        try #require(await panel.press(folder.lastPathComponent))
        try #require(await eventually { panel.shows("alpha") })
    }

    @Test func aCrashNotifiesWithoutTheOutputAndGoesAwayWhenCleared() async throws {
        let run = try await closedServer(in: try project("alpha"))
        #expect(notifications.asked == 1)
        try #require(await eventually { self.notifications.shown.count == 1 })
        let shown = try #require(notifications.shown.first?.value)
        #expect(shown == "Server crashed in alpha\nIt closed with error 3. Click to see its last output.")
        model.runner.dismiss(run)
        #expect(notifications.shown.isEmpty)

        model.settings.notifiesOfCrashes = false
        _ = try await closedServer(in: try project("beta"))
        try await Task.sleep(for: .milliseconds(300))
        #expect(notifications.shown.isEmpty && notifications.asked == 1)
    }

    @Test func clickingANotificationShowsThatServersOutput() async throws {
        _ = try await closedServer(in: try project("beta"))
        try #require(await eventually { self.notifications.shown.count == 1 })
        let beta = try #require(notifications.shown.first?.key)
        let window = HiddenWindow(model.window)
        defer { window.close() }
        // Another one that closed goes first in the list, and the window opens on it.
        _ = try await closedServer(in: try project("alpha"))
        try #require(await eventually { self.notifications.shown.count == 2 })
        let alpha = try #require(notifications.shown.first { $0.key != beta }?.key)
        notifications.click?(alpha)
        try #require(await eventually { window.window.title == "alpha" && window.shows("made-up error") })
        notifications.click?(beta)
        try #require(await eventually { window.window.title == "beta" && window.shows("made-up error") })
        #expect(model.crashAlerts.clicks == 2)
        // One that isn't about a server anymore still opens the window, and changes nothing in it.
        notifications.click?("old")
        #expect(model.crashAlerts.clicks == 3 && model.crashAlerts.clicked == nil)
    }

    @Test func settingsSaysWhenNotificationsAreTurnedOff() async throws {
        notifications.isTurnedOff = true
        let window = HiddenWindow(model.settingsWindow, size: .init(width: 420, height: 600))
        defer { window.close() }
        try #require(await eventually { window.shows("Notifications for Wyskr are turned off") && window.shows("Open Notifications…") })
        model.settings.notifiesOfCrashes = false
        try #require(await eventually { !window.shows("Notifications for Wyskr are turned off") })
        // Turning it on asks, and then it shows what the person answered.
        notifications.isTurnedOff = false
        model.settings.notifiesOfCrashes = true
        try #require(await eventually { self.notifications.asked == 1 && !self.model.crashAlerts.areTurnedOff })
        #expect(!window.shows("Notifications for Wyskr are turned off"))
    }

    @Test func aServerLeftRunningSaysWhyItHasNoOutput() async throws {
        let alpha = try project("alpha")
        model.store.setStartCommand("printf 'made-up %s\\n' output; exec nc -lk 127.0.0.1 0", for: alpha)
        await model.servers.look()
        let command = try #require(model.servers.commands(in: alpha).first)
        #expect(model.runner.start(command.id, in: alpha, approving: command) == .started)
        try #require(await eventually { self.model.runner.run(of: command.id)?.output.contains("made-up output") == true })
        await model.runner.quit(stoppingServers: model.settings.stopsServersOnQuit)

        let defaults = try #require(UserDefaults(suiteName: folder.appending(path: ".settings").path))
        let next = AppModel(defaults: defaults, notifications: notifications)
        let window = HiddenWindow(next.window)
        defer { window.close() }
        #expect(await eventually { window.shows("Output") && window.shows("kept running while Wyskr was closed") })
        #expect(!window.shows("made-up output"))
        await next.runner.stopAll()
        try #require(await eventually { next.runner.run(of: command.id) == nil })
    }

    @Test func settingsHasASwitchForStoppingServers() async throws {
        let window = HiddenWindow(model.settingsWindow, size: .init(width: 420, height: 600))
        defer { window.close() }
        try #require(await eventually { window.shows("Stop servers when Wyskr quits") })
        #expect(!model.settings.stopsServersOnQuit)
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

    @Test func outputOpensAtItsEndAndFollowsNewLines() throws {
        let view = OutputScrollView()
        let text = try #require(view.documentView as? NSTextView)
        func isAtEnd() -> Bool { abs(view.contentView.bounds.maxY - text.frame.maxY) < 1 }
        let lines = (1...500).map { "line \($0)" }.joined(separator: "\n")
        view.show(lines)
        view.setFrameSize(NSSize(width: 400, height: 200))
        #expect(isAtEnd() && text.frame.height > 200)
        view.show(lines + "\nnew")
        #expect(isAtEnd())
        view.setFrameSize(NSSize(width: 300, height: 120))
        #expect(isAtEnd())

        // New lines leave someone who scrolled up, and what they selected, alone.
        view.contentView.scroll(to: NSPoint(x: 0, y: 50))
        text.setSelectedRange(NSRange(location: 0, length: 6))
        view.show(lines + "\nnew\nnewer")
        #expect(view.contentView.bounds.minY == 50)
        #expect(text.selectedRange() == NSRange(location: 0, length: 6) && text.string.hasSuffix("newer"))

        // A full output loses its oldest lines as new ones come, also in the middle of a line, and keeps what's selected.
        let full = (1...500).map { "line \($0)" }.joined(separator: "\n")
        let later = String((1...503).map { "line \($0)" }.joined(separator: "\n").dropFirst(9))
        view.show(full)
        text.setSelectedRange((full as NSString).range(of: "line 400"))
        view.show(later)
        #expect(text.string == later)
        #expect((text.string as NSString).substring(with: text.selectedRange()) == "line 400")
        let same = String(repeating: "same\n", count: 300)
        view.show(same + "end")
        view.show(same.dropFirst(10) + "end\nmore 🐈")
        #expect(text.string == same.dropFirst(10) + "end\nmore 🐈")
        view.show("something else")
        #expect(text.string == "something else")

        let short = OutputScrollView()
        short.show("one line")
        short.setFrameSize(NSSize(width: 400, height: 200))
        #expect(short.contentView.bounds.minY == 0)
    }

    @Test func theIconHasARightClickMenu() async throws {
        let window = HiddenWindow(model.menuBarIcon, size: .init(width: 40, height: 40))
        defer { window.close() }
        try #require(await eventually { self.model.rightClickMenu.menu != nil })
        let menu = try #require(model.rightClickMenu.menu)
        menu.update()
        #expect(menu.items.map(\.title) == ["Open Wyskr", "Check for updates…", "Settings…", "Quit"])
    }

    @Test func everyPlaceOffersANewerVersion() async throws {
        // Never asks GitHub, because the answer is already there and isn't a day old.
        let defaults = try #require(UserDefaults(suiteName: folder.appending(path: ".update-settings").path))
        defaults.set(true, forKey: AppSettings.checksForUpdatesKey)
        defaults.set("999.0.0", forKey: UpdateMonitor.latestKey)
        defaults.set(Date.now, forKey: UpdateMonitor.lastAnswerKey)
        let updated = AppModel(defaults: defaults, version: "0.1.0", notifications: notifications)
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
        #expect(menu.items.map(\.title) == ["Get Wyskr 999.0.0", "Open Wyskr", "Check for updates…", "Settings…", "Quit"])

        updated.settings.checksForUpdates = false
        for (window, name) in places {
            #expect(await eventually { !window.shows("Get Wyskr") }, "\(name)")
        }
        #expect(await eventually { menu.update(); return menu.items.count == 4 })
        (places.map(\.0) + [icon]).forEach { $0.close() }
    }

    @Test func settingsChecksForUpdatesAgain() async throws {
        let defaults = try #require(UserDefaults(suiteName: folder.appending(path: ".refresh-settings").path))
        defaults.set("0.1.0", forKey: UpdateMonitor.latestKey)
        defaults.set(Date.now.addingTimeInterval(-7200), forKey: UpdateMonitor.lastAnswerKey)
        model.settings.checksForUpdates = true
        // Stands in for GitHub, and waits until the test lets it answer.
        let (answers, gitHub) = AsyncStream.makeStream(of: AppVersion?.self)
        var asked = 0
        let updates = UpdateMonitor(settings: model.settings, defaults: defaults, current: AppVersion("0.1.0")) {
            await MainActor.run { asked += 1 }
            for await answer in answers {
                guard let answer else { break }
                return answer
            }
            throw GitHub.Failure.unavailable
        }
        let window = HiddenWindow(SettingsView().environment(updates).reads(model), size: .init(width: 420, height: 600))
        defer { window.close() }

        try #require(await eventually { window.shows("0.1.0, checked 2 hours ago.") })
        #expect(asked == 0)
        try #require(await window.press("Check for updates"))
        try #require(await eventually { window.shows("Checking GitHub…") && asked == 1 })
        // It's off while it checks, so this finds nothing to press or a button that does nothing.
        _ = window.pressNow("Check for updates")
        try await Task.sleep(for: .milliseconds(300))
        #expect(asked == 1, "A second check started while one was running")
        gitHub.yield(AppVersion("0.1.0"))
        try #require(await eventually { window.shows("You have the latest version") && window.shows("0.1.0, checked just now.") })

        try #require(await window.press("Check for updates"))
        gitHub.yield(AppVersion("0.2.0"))
        try #require(await eventually { window.shows("Get Wyskr 0.2.0") && window.shows("You have 0.1.0, checked just now.") })

        try #require(await window.press("Check for updates"))
        gitHub.yield(nil)
        try #require(await eventually { window.shows("No answer to the last check.") })
        #expect(asked == 3)
    }

    @Test func theWindowAlwaysHasTheGearButton() async throws {
        let gear = ["About Wyskr", "Check for updates…", "Settings…", "Quit"]
        let empty = AppModel(defaults: try #require(UserDefaults(suiteName: folder.appending(path: ".empty-settings").path)), notifications: notifications)
        for (model, name) in [(model, "with projects"), (empty, "without projects")] {
            let window = HiddenWindow(model.window)
            for place in AppPlace.allCases {
                model.settings.place = place
                #expect(await eventually { window.toolbarMenus["Wyskr"] == gear }, "\(place), \(name): \(window.toolbarMenus)")
            }
            window.close()
        }

        // It keeps waiting to hear about the projects' servers, because this only looks for those of a list without any.
        let loading = HiddenWindow(MainWindow().environment(ServerMonitor(store: empty.store)).reads(model))
        #expect(await eventually { loading.toolbarMenus["Wyskr"] == gear }, "while projects load")
        #expect(!loading.shows("Uncommitted"), "a project opened, so nothing was loading")
        loading.close()
    }

    @Test func aCheckSaysWhatItFound() throws {
        let current = AppVersion("0.1.0"), newer = try #require(AppVersion("0.2.0"))
        func says(_ answer: UpdateAnswer) -> [String] {
            let alert = UpdateAlert.alert(for: answer, current: current)
            return [alert.messageText, alert.informativeText] + alert.buttons.map(\.title)
        }
        #expect(says(.newer(newer)) == ["Wyskr 0.2.0 is out", "You have 0.1.0.", "Get Wyskr 0.2.0", "Not now"])
        #expect(says(.upToDate) == ["You have the latest version", "Wyskr 0.1.0", "Done"])
        #expect(says(.noAnswer).first == "No answer from GitHub")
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

    @Test func refreshingInThePanelAndTheWindow() async throws {
        let panel = HiddenWindow(model.panel, size: .init(width: 360, height: 620)), window = HiddenWindow(model.window)
        defer { panel.close(); window.close() }
        for (place, name) in [(panel, "alpha"), (window, "beta")] {
            try #require(await eventually { self.model.refresher.phase == .idle })
            let places = window.toolbarPlaces
            #expect(!places.isEmpty)
            let project = try project(name)
            try Data("new".utf8).write(to: project.folder.appending(path: "new"))
            try #require(await place === window ? place.pressInToolbar("Refresh") : place.press("Refresh"))
            try #require(await eventually { self.model.refresher.phase == .working })
            try await Task.sleep(for: .milliseconds(400))
            #expect(window.toolbarPlaces == places, "The toolbar moved for the spinner")
            try #require(await eventually { self.model.refresher.phase == .done })
            #expect(self.model.git.state(of: project)?.summary == "main · 1 change")
        }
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

/// Keeps the notifications instead of showing them.
@MainActor
private final class TestNotifications: Notifications {
    var shown: [String: String] = [:]
    var asked = 0
    var isTurnedOff = false
    var click: (@MainActor (String) -> Void)?

    func ask() async { asked += 1 }
    func areTurnedOff() async -> Bool { isTurnedOff }
    func show(_ id: String, title: String, text: String) async { shown[id] = "\(title)\n\(text)" }
    func remove(_ ids: [String]) { for id in ids { shown[id] = nil } }
    func onClick(_ action: @escaping @MainActor (String) -> Void) { click = action }
}
