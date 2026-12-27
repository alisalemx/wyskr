import AppKit
import SwiftUI

/// The menu that a right-click or Control-click on the menu bar icon opens. SwiftUI has no way to give the icon one, so this
/// catches the click before the icon does. A plain click goes through and opens the panel.
///
/// The click comes in one of two ways. A right-click, and on macOS 26 a Control-click too, is an event in the icon's window.
/// Since macOS 27, the system handles what it takes for a plain click and asks the icon to open its panel, which `ClickGate` answers.
@MainActor
@Observable
final class RightClickMenu {
    /// Set by the panel once it has been open.
    @ObservationIgnored var closePanel: DismissAction?
    @ObservationIgnored private(set) var menu: NSMenu?
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var gate: AnyObject?
    @ObservationIgnored private var isOpen = false
    @ObservationIgnored private var closed = Date.distantPast

    /// Called each time the icon is added to the menu bar.
    func start(items: some View) {
        menu = NSHostingMenu(rootView: items)
        // Once SwiftUI has finished adding the icon.
        DispatchQueue.main.async { self.addGate() }
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
            guard let self, event.window?.className == Self.iconWindow,
                  event.type == .rightMouseDown || Self.isForMenu(buttons: 1, keys: event.modifierFlags) else { return event }
            open()
            return nil
        }
    }

    /// The window macOS gives every menu bar icon, which has no public name.
    private static let iconWindow = "NSStatusBarWindow"

    private var button: NSStatusBarButton? {
        func button(in view: NSView) -> NSStatusBarButton? {
            view as? NSStatusBarButton ?? view.subviews.lazy.compactMap(button).first
        }
        return NSApp.windows.lazy.filter { $0.className == Self.iconWindow }.compactMap { $0.contentView.flatMap(button) }.first
    }

    /// Whether a click is one for the menu, from the mouse buttons and the keys that are down.
    static func isForMenu(buttons: Int, keys: NSEvent.ModifierFlags) -> Bool {
        // VoiceOver presses the icon with Control and Option held down, and that opens the panel.
        buttons & 2 != 0 || (keys.contains(.control) && !keys.contains(.option))
    }

    /// Whether to open the panel for a click. Opens the menu when the click was for that.
    fileprivate func letsPanelOpen() -> Bool {
        // The click that closes the menu only does that, like with any other menu.
        if isOpen || Date.now.timeIntervalSince(closed) < 0.2 { return false }
        guard Self.isForMenu(buttons: NSEvent.pressedMouseButtons, keys: NSEvent.modifierFlags) else { return true }
        open()
        return false
    }

    private func open() {
        closePanel?()
        // After this click is over with, because an open menu holds up everything that comes after it.
        DispatchQueue.main.async { [self] in
            guard !isOpen, let menu, let button, let window = button.window else { return }
            isOpen = true
            button.highlight(true)
            menu.popUp(positioning: nil, at: window.frame.origin, in: nil)
            button.highlight(false)
            isOpen = false
            closed = .now
        }
    }

    private func addGate() {
        // Xcode 26 doesn't know about this part of macOS 27.
        #if compiler(>=6.4)
        guard #available(macOS 27, *), let window = button?.window, window.responds(to: Selector(("statusItem"))),
              let item = window.value(forKey: "statusItem") as? NSStatusItem,
              let panel = item.expandedInterfaceDelegate, !(panel is ClickGate) else { return }
        let gate = ClickGate(menu: self, panel: panel)
        // The icon doesn't keep it.
        self.gate = gate
        item.expandedInterfaceDelegate = gate
        #endif
    }
}

#if compiler(>=6.4)
/// Stands between macOS and SwiftUI's panel, and only passes on the clicks that are for the panel.
@available(macOS 27, *)
@MainActor
final class ClickGate: NSObject, @MainActor NSStatusItemExpandedInterfaceDelegate {
    private weak var menu: RightClickMenu?
    private weak var panel: NSStatusItemExpandedInterfaceDelegate?
    private var isPanelOpen = false

    init(menu: RightClickMenu, panel: NSStatusItemExpandedInterfaceDelegate) {
        self.menu = menu
        self.panel = panel
    }

    func statusItem(_ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession) {
        guard menu?.letsPanelOpen() ?? true else { return session.cancel() }
        isPanelOpen = true
        panel?.statusItem(statusItem, didBegin: session)
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
        guard isPanelOpen else { return }
        isPanelOpen = false
        panel?.statusItemDidEndExpandedInterfaceSession(statusItem, animated: animated)
    }
}
#endif

/// What the end of the panel and the right-click menu both have.
struct AppItems: View {
    let openWindow: OpenWindowAction
    let openSettings: OpenSettingsAction
    var closePanel: DismissAction?

    var body: some View {
        // Teal, because it opens a page like the other links. A real menu leaves the colour out.
        UpdateButton(closePanel: closePanel).foregroundStyle(Color(.linkTeal))
        Button("Open Wyskr") {
            closePanel?()
            openWindow(id: WyskrApp.windowID)
            NSApp.activate()
        }
        Button("Settings…") {
            closePanel?()
            // First, because macOS may not open Settings for an app that isn't in front.
            NSApp.activate()
            openSettings()
        }
        Button("Quit") { NSApp.terminate(nil) }
    }
}
