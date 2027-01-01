import AppKit
import SwiftUI
@testable import WyskrCore

/// The app's own type isn't here, because it would open real windows. The views only need the window's name from it.
enum WyskrApp {
    static let windowID = "main"
}

/// Shows a view in a window that's see-through and lets clicks pass, and uses it the way VoiceOver does.
@MainActor
final class HiddenWindow {
    let window: NSWindow

    init(_ content: some View, size: NSSize = .init(width: 900, height: 620)) {
        let app = NSApplication.shared
        // Never in the Dock and never in front.
        app.setActivationPolicy(.prohibited)
        // SwiftUI only describes its views when something like VoiceOver asks.
        app.perform(Selector(("accessibilitySetValue:forAttribute:")), with: true, with: "AXEnhancedUserInterface")
        window = SeeThroughWindow(contentRect: .init(origin: .zero, size: size), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        let host = NSHostingController(rootView: content)
        host.sceneBridgingOptions = .toolbars
        window.contentViewController = host
        window.setContentSize(size)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
    }

    func close() {
        window.attachedSheet.map(window.endSheet)
        window.close()
    }

    private static func all(in element: Any) -> [NSObject] {
        guard let element = element as? NSObject else { return [] }
        return [element] + ((element as AnyObject).accessibilityChildren?() ?? []).flatMap(all)
    }

    /// Everything that can be read or pressed, in the sheet when there is one.
    private var elements: [NSObject] {
        guard let content = (window.attachedSheet ?? window).contentView else { return [] }
        return Self.all(in: content)
    }

    private static func text(of element: NSObject) -> String {
        // Looked up by name, because SwiftUI's own elements answer these without saying that they're an `NSAccessibilityProtocol`.
        let element = element as AnyObject
        return [element.accessibilityLabel?(), element.accessibilityTitle?(), (element.accessibilityValue as (() -> Any?)?)?() as? String]
            .compactMap(\.self).joined(separator: " ")
    }

    /// What it says, from top to bottom.
    var texts: [String] { elements.map(Self.text) }

    func shows(_ text: String) -> Bool { texts.contains { $0.contains(text) } }

    /// The items in each of the toolbar's menus, by the menu's name.
    var toolbarMenus: [String: [String]] {
        let menus = (window.toolbar?.items ?? []).compactMap(\.menuFormRepresentation).compactMap { item in
            item.submenu.map { menu in
                menu.update()
                return (item.title, menu.items.map(\.title))
            }
        }
        return Dictionary(menus) { first, _ in first }
    }

    /// Where the toolbar's buttons are, and the glass behind them.
    var toolbarPlaces: [NSRect] {
        func all(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap(all) }
        guard let frame = window.contentView?.superview else { return [] }
        return all(in: frame).filter { view in ["ToolbarItemViewer", "ToolbarPlatterView"].contains { view.className.contains($0) } }
            .map { $0.convert($0.bounds, to: nil) }.sorted { ($0.minX, $0.width) < ($1.minX, $1.width) }
    }

    /// Presses a button in the toolbar, which is outside the window's content. It only looks inside buttons and not menus,
    /// because asking SwiftUI about those this way crashes.
    func pressInToolbar(_ label: String) async -> Bool {
        await eventually {
            (self.window.toolbar?.items ?? []).filter { $0.label == label }.compactMap(\.view).flatMap(Self.all).contains {
                ($0 as AnyObject).accessibilityRole?() == .button && ($0 as AnyObject).accessibilityPerformPress?() == true
            }
        }
    }

    /// Presses the button, or the link, once it's there. False when it never comes.
    func press(_ label: String, role: NSAccessibility.Role = .button) async -> Bool {
        await eventually { self.pressNow(label, role: role) }
    }

    /// Presses it without waiting for it.
    func pressNow(_ label: String, role: NSAccessibility.Role = .button) -> Bool {
        elements.contains {
            let button = $0 as AnyObject
            return button.accessibilityRole?() == role && Self.text(of: $0).contains(label) && button.accessibilityPerformPress?() == true
        }
    }
}

/// Hides its sheets too, because macOS can put those on screen.
private final class SeeThroughWindow: NSWindow {
    override func beginSheet(_ sheet: NSWindow, completionHandler: ((NSApplication.ModalResponse) -> Void)?) {
        sheet.alphaValue = 0
        sheet.ignoresMouseEvents = true
        super.beginSheet(sheet, completionHandler: completionHandler)
    }
}

/// Waits up to eight seconds for something to become true.
@MainActor
func eventually(_ isTrue: () -> Bool) async -> Bool {
    for _ in 0..<80 {
        if isTrue() { return true }
        try? await Task.sleep(for: .milliseconds(100))
    }
    return isTrue()
}
