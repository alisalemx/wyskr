import Carbon
import Foundation
import Testing
@testable import WyskrCore

/// Uses F20 with every modifier for anything that macOS hears about, because no keyboard here has it.
@MainActor
@Suite(.serialized)
final class PanelShortcutTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "wyskr-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
    private let defaults: UserDefaults
    private let rare = PanelShortcut(key: kVK_F20, modifiers: [.command, .control, .option, .shift])

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A full path keeps the settings file in the test's folder.
        defaults = try #require(UserDefaults(suiteName: folder.appending(path: "settings").path))
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Lets a change to the settings reach the listener.
    private func settle(until isTrue: () -> Bool) async {
        for _ in 0..<100 where !isTrue() { await Task.yield() }
    }

    @Test func startsWithNoneAndRemembersOne() {
        let settings = AppSettings(defaults: defaults)
        #expect(settings.panelShortcut == nil)
        settings.panelShortcut = rare
        #expect(AppSettings(defaults: defaults).panelShortcut == rare)
        settings.panelShortcut = nil
        #expect(AppSettings(defaults: defaults).panelShortcut == nil)
    }

    @Test func ignoresASavedOneItCannotRead() {
        defaults.set("moon", forKey: AppSettings.panelShortcutKey)
        #expect(AppSettings(defaults: defaults).panelShortcut == nil)
        defaults.set([13], forKey: AppSettings.panelShortcutKey)
        #expect(AppSettings(defaults: defaults).panelShortcut == nil)
    }

    @Test func leavesEverydayKeysToOtherApps() {
        func problem(_ key: Int, _ modifiers: PanelShortcut.Modifiers) -> PanelShortcut.Problem? { PanelShortcut(key: key, modifiers: modifiers).problem(macOS: []) }
        #expect(problem(kVK_ANSI_C, .command) == .needsTwoModifiers)
        #expect(problem(kVK_ANSI_Z, [.command, .shift]) == .needsTwoModifiers)
        #expect(problem(kVK_ANSI_C, .control) == .needsTwoModifiers)
        #expect(problem(kVK_ANSI_E, [.option, .shift]) == .needsTwoModifiers)
        #expect(problem(kVK_ANSI_W, []) == .needsTwoModifiers)
        #expect(problem(kVK_ANSI_W, [.command, .control]) == nil)
        #expect(problem(kVK_F6, []) == nil)
    }

    @Test func leavesTheMacsOwnKeysAlone() {
        #expect(PanelShortcut(key: kVK_ANSI_Q, modifiers: [.command, .control]).problem() == .usedByMacOS)
        #expect(PanelShortcut(key: kVK_ANSI_D, modifiers: [.command, .option]).problem(macOS: [[kVK_ANSI_D, cmdKey | optionKey]]) == .usedByMacOS)
    }

    @Test func readsLikeAMacMenu() {
        #expect(PanelShortcut(key: kVK_Space, modifiers: [.command, .shift, .option, .control]).text == "⌃⌥⇧⌘Space")
        #expect(PanelShortcut(key: kVK_LeftArrow, modifiers: [.command, .control]).spokenText == "Control-Command-Left Arrow")
        #expect(PanelShortcut(key: kVK_ANSI_1, modifiers: [.command, .control]).text.count == 3)
    }

    @Test func hearsItsKeysAndOnlyWhileThereIsAPanel() async {
        let settings = AppSettings(defaults: defaults)
        let listener = ShortcutListener(settings: settings)
        var presses = 0
        listener.start { presses += 1 }
        defer { listener.stop() }
        #expect(listener.shortcut == nil)

        settings.panelShortcut = rare
        await settle { listener.shortcut == self.rare }
        #expect(listener.shortcut == rare)
        #expect(!listener.isTaken)
        Self.send(signature: 0x5779_736B)
        #expect(presses == 1)
        Self.send(signature: 1)
        #expect(presses == 1, "Another shortcut isn't this one")

        listener.isPaused = true
        #expect(listener.shortcut == nil)
        listener.isPaused = false
        #expect(listener.shortcut == rare)

        settings.place = .dock
        await settle { listener.shortcut == nil }
        #expect(listener.shortcut == nil)
        settings.place = .menuBar
        await settle { listener.shortcut == self.rare }
        #expect(listener.shortcut == rare)

        settings.panelShortcut = nil
        await settle { listener.shortcut == nil }
        #expect(listener.shortcut == nil)
    }

    @Test func saysWhenAnotherAppKeepsTheKeys() throws {
        var other: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(rare.key), UInt32(rare.modifiers.rawValue), EventHotKeyID(signature: 1, id: 1), GetApplicationEventTarget(),
                                         OptionBits(kEventHotKeyExclusive), &other)
        try #require(status == noErr)
        let settings = AppSettings(defaults: defaults)
        settings.panelShortcut = rare
        let listener = ShortcutListener(settings: settings)
        #expect(listener.problem(with: rare) == .usedByAnotherApp)
        listener.start {}
        #expect(listener.isTaken)
        UnregisterEventHotKey(other)
        #expect(listener.problem(with: rare) == nil)
        listener.stop()
    }

    /// What macOS sends when the keys are pressed. It only goes to this process.
    private static func send(signature: OSType) {
        var event: EventRef?
        CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, EventAttributes(kEventAttributeNone), &event)
        var id = EventHotKeyID(signature: signature, id: 1)
        SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &id)
        SendEventToEventTarget(event, GetApplicationEventTarget())
        ReleaseEvent(event)
    }
}
