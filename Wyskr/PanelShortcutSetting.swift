import AppKit
import Carbon.HIToolbox
import SwiftUI
import WyskrCore

/// Records the keys that open the panel. It's off without the menu bar icon, because there's no panel then.
struct PanelShortcutSetting: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ShortcutListener.self) private var listener

    @State private var isRecording = false
    /// The keys that were just turned down, and why.
    @State private var refused: (shortcut: PanelShortcut, problem: PanelShortcut.Problem)?

    var body: some View {
        LabeledContent {
            HStack(spacing: 8) {
                if isRecording {
                    Text("Press keys…")
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        // Like a field that's ready for typing.
                        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 2) }
                    Button("Cancel") { stop() }
                } else if let shortcut = settings.panelShortcut {
                    Button(shortcut.text) { record() }
                        .help("Change shortcut…")
                        .accessibilityLabel("Change shortcut, \(shortcut.spokenText)")
                    Button("Remove shortcut", systemImage: "xmark.circle.fill") { settings.panelShortcut = nil }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        // A borderless button with its own colour doesn't fade by itself when it's off.
                        .opacity(settings.place.isInMenuBar ? 1 : 0.4)
                        .help("Remove shortcut")
                } else {
                    Button("Set shortcut…") { record() }
                }
            }
            .fixedSize()
        } label: {
            Text("Panel shortcut")
            // Darker when it says why keys were turned down, so it isn't missed.
            Text(note).foregroundStyle(refused == nil ? .secondary : .primary)
        }
        .disabled(!settings.place.isInMenuBar)
        .background { if isRecording { KeyRecorder(press: press, stop: stop) } }
        .onDisappear(perform: stop)
        .onChange(of: settings.place) { stop() }
    }

    private var note: String {
        if !settings.place.isInMenuBar { return "Show Wyskr in the menu bar to use it." }
        if let refused {
            return switch refused.problem {
            case .needsTwoModifiers: "\(refused.shortcut.text) needs two of ⌃, ⌥, and ⌘."
            case .usedByMacOS: "macOS already uses \(refused.shortcut.text)."
            case .usedByAnotherApp: "Another app already uses \(refused.shortcut.text)."
            }
        }
        if isRecording { return "Use two of ⌃, ⌥, and ⌘ with a key." }
        if listener.isTaken { return "Another app is using these keys, so they don’t open the panel. Change them here or in that app." }
        return "Opens the panel from any app."
    }

    private func record() {
        refused = nil
        isRecording = true
        // The old keys can be pressed again without opening the panel.
        listener.isPaused = true
        AccessibilityNotification.Announcement("Press keys").post()
    }

    private func stop() {
        guard isRecording else { return }
        isRecording = false
        refused = nil
        listener.isPaused = false
    }

    private func press(_ shortcut: PanelShortcut) {
        if let problem = listener.problem(with: shortcut) {
            refused = (shortcut, problem)
            return AccessibilityNotification.Announcement(note).post()
        }
        settings.panelShortcut = shortcut
        stop()
        AccessibilityNotification.Announcement("Panel shortcut set to \(shortcut.spokenText)").post()
    }
}

/// Takes the keys pressed in its window, before a menu or a button can act on them.
private struct KeyRecorder: NSViewRepresentable {
    let press: (PanelShortcut) -> Void
    let stop: () -> Void

    func makeNSView(context: Context) -> RecorderView { RecorderView() }

    func updateNSView(_ view: RecorderView, context: Context) {
        view.press = press
        view.stop = stop
    }
}

private final class RecorderView: NSView {
    var press: ((PanelShortcut) -> Void)?
    var stop: (() -> Void)?
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        guard let window else { return }
        // Someone who goes to another window is done here.
        NotificationCenter.default.addObserver(self, selector: #selector(leave), name: NSWindow.didResignKeyNotification, object: window)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window == self.window else { return event }
            return take(event) ? nil : event
        }
    }

    @objc private func leave() { stop?() }

    private func take(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags
        let signs: [(NSEvent.ModifierFlags, PanelShortcut.Modifiers)] = [(.command, .command), (.shift, .shift), (.option, .option), (.control, .control)]
        let modifiers = PanelShortcut.Modifiers(signs.filter { flags.contains($0.0) }.map(\.1))
        if modifiers.isEmpty, Int(event.keyCode) == kVK_Escape {
            stop?()
            return true
        }
        // Still move between the buttons, or press Cancel, with the keyboard.
        if modifiers.isSubset(of: .shift), [kVK_Tab, kVK_Space, kVK_Return].contains(Int(event.keyCode)) { return false }
        if !event.isARepeat { press?(PanelShortcut(key: Int(event.keyCode), modifiers: modifiers)) }
        return true
    }
}
