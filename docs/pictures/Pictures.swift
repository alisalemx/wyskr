import AppKit
import SwiftUI
import WyskrCore

/// The app's own type isn't here, because it would open real windows. The views only need the window's name from it.
enum WyskrApp {
    static let windowID = "main"
}

/// Draws the window and the menu bar panel into image files, from the app's own views and the projects draw.sh made up.
@main
struct Pictures {
    static func main() async throws {
        let projects = URL(filePath: CommandLine.arguments[1]), output = URL(filePath: CommandLine.arguments[2])
        let app = NSApplication.shared
        // Never in the Dock and never in front.
        app.setActivationPolicy(.prohibited)
        app.finishLaunching()

        let suite = "ca.fluffypixel.wyskr.pictures.settings"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        let defaults = UserDefaults(suiteName: suite)!
        let settings = AppSettings(defaults: defaults)
        let store = ProjectStore(defaults: defaults)
        let git = GitMonitor(settings: settings)
        let servers = ServerMonitor(store: store)
        let runner = ServerRunner(monitor: servers, defaults: defaults)
        let alerts = CrashAlerts(runner: runner, settings: settings, notifications: NoNotifications())
        await store.addParentFolder(projects)
        for project in store.projects where ["night-market", "pocket-synth", "tide-table"].contains(project.name) { store.setPinned(true, for: project) }
        await servers.look()

        for project in store.projects where ["driftwood", "night-market"].contains(project.name) {
            for command in servers.commands(in: project) { _ = runner.start(command.id, in: project, approving: command) }
        }
        while store.projects.flatMap(servers.servers).count < 3 { try await Task.sleep(for: .milliseconds(200)) }

        func hidden(_ content: some View, _ size: NSSize, hasTitleBar: Bool = true) -> HiddenWindow {
            HiddenWindow(size: size, hasTitleBar: hasTitleBar, content: content
                .environment(settings).environment(store).environment(git).environment(servers).environment(runner)
                .environment(Refresher(store: store, git: git, servers: servers))
                .environment(alerts).environment(UpdateMonitor(settings: settings, defaults: defaults, version: "0.1.0")).environment(RightClickMenu())
                .environment(ShortcutListener(settings: settings)))
        }
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            app.appearance = NSAppearance(named: appearance)
            let window = hidden(MainWindow(), .init(width: 900, height: 620))
            let running = store.projects.first { $0.name == "driftwood" }
            let list = hidden(Sidebar(projects: store.projects, selection: .constant(Set([running?.id].compactMap(\.self)))).arrangesProjects().listStyle(.sidebar).environment(\.controlActiveState, .key), .init(width: 250, height: 522))
            let panel = hidden(MenuBarPanel(), .init(width: MenuBarPanel.width, height: 615), hasTitleBar: false)
            try await Task.sleep(for: .seconds(3))

            try window.picture(sidebar: list).save(to: output.appending(path: "window-\(name).png"))
            try panel.picture().save(to: output.appending(path: "panel-\(name).png"))
            [window, list, panel].forEach { $0.close() }
        }
        await runner.stopAll()
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }
}

/// The pictures never show a notification or ask to.
private struct NoNotifications: Notifications {
    func ask() async {}
    func areTurnedOff() async -> Bool { false }
    func show(_ id: String, title: String, text: String) async {}
    func remove(_ ids: [String]) {}
    func onClick(_ action: @escaping @MainActor (String) -> Void) {}
}

/// A window that looks like the one in front, but is see-through and far off screen.
private final class HiddenWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    @objc(_hasActiveAppearance) var hasActiveAppearance: Bool { true }
    @objc(_hasKeyAppearance) var hasKeyAppearance: Bool { true }
    @objc(_hasMainAppearance) var hasMainAppearance: Bool { true }
    override func constrainFrameRect(_ frame: NSRect, to screen: NSScreen?) -> NSRect { frame }

    convenience init(size: NSSize, hasTitleBar: Bool, content: some View) {
        self.init(contentRect: .init(origin: .zero, size: size),
                  styleMask: hasTitleBar ? [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView] : .borderless, backing: .buffered, defer: false)
        let host = NSHostingController(rootView: content)
        host.sceneBridgingOptions = [.toolbars, .title]
        contentViewController = host
        setContentSize(size)
        isReleasedWhenClosed = false
        tabbingMode = .disallowed
        alphaValue = 0
        setFrameOrigin(.init(x: -20000, y: -20000))
        orderBack(nil)
    }

    /// The whole window, with its list drawn from `sidebar`. The real one is on glass, and only the screen can colour what's on glass.
    func picture(sidebar: HiddenWindow) -> NSImage {
        let frame = contentView!.superview!
        for view in frame.descendants {
            // Blurs what's under it on screen, and would cover it here.
            if ["ScrollPocket", "BackdropView"].contains(where: view.className.contains) { view.isHidden = true }
            if view is NSOutlineView { view.isHidden = true }
            (view as? NSGlassEffectView)?.contentView?.appearance = NSApp.appearance
        }
        let realList = frame.descendants.first { $0 is NSOutlineView } as! NSOutlineView
        let list = sidebar.contentView!.descendants.first { $0 is NSOutlineView } as! NSOutlineView
        for case let row as NSTableRowView in list.descendants where row.isSelected { row.isEmphasized = true }
        RunLoop.main.run(until: .now + 0.3)

        // The toolbar's icons are white until the screen colours them.
        let icons = frame.descendants.filter { $0.className.contains("ToolbarItemHosting") }.flatMap { view in
            (view.layer?.sublayers ?? []).filter { $0.filters?.isEmpty == false }.compactMap { layer in
                layer.image(in: .labelColor).map { (image: $0, frame: view.convert(layer.frame, to: nil)) }
            }
        }
        let bitmap = frame.bitmap()
        let field = frame.descendants.first { $0 is NSSearchField }!
        let search = field.convert(field.bounds, to: nil)
        // Lines up the first rows, because the two lists have a different space above them.
        let top = realList.convert(realList.rect(ofRow: 0), to: nil).maxY + list.rect(ofRow: 0).minY
        return NSImage(size: frame.bounds.size, flipped: false) { bounds in
            bitmap.draw(in: bounds)
            // The search field's edge sticks out a little at both ends when it's drawn this way.
            let around = NSBezierPath(rect: search.insetBy(dx: -4, dy: -1))
            around.append(NSBezierPath(roundedRect: search.insetBy(dx: -0.75, dy: -0.75), xRadius: 15, yRadius: 15))
            around.windingRule = .evenOdd
            bitmap.colorAt(x: 8, y: bitmap.pixelsHigh / 2)?.setFill()
            around.fill()
            for icon in icons { NSImage(cgImage: icon.image, size: icon.frame.size).draw(in: icon.frame) }
            let rows = list.bitmap(), place = NSRect(x: 0, y: top - list.bounds.height, width: list.bounds.width, height: list.bounds.height)
            // The headings come out fainter than on glass, so they get the grey the panel's headings have.
            let headings = NSBezierPath()
            for view in list.descendants where view.className.contains("ListTableHeaderView") {
                let heading = view.convert(view.bounds, to: list)
                headings.appendRect(.init(x: 0, y: top - heading.maxY, width: place.width, height: heading.height))
            }
            let others = NSBezierPath(rect: place)
            others.append(headings)
            others.windingRule = .evenOdd
            NSGraphicsContext.saveGraphicsState()
            others.addClip()
            rows.add(to: place)
            NSGraphicsContext.restoreGraphicsState()
            headings.addClip()
            NSImage(size: place.size, flipped: false) { all in
                rows.draw(in: all)
                NSColor.secondaryLabelColor.setFill()
                all.fill(using: .sourceIn)
                return true
            }.draw(in: place)
            return true
        }
    }

    /// Only what's in the window, on a plain background. The real panel is see-through, and only the screen can show that.
    func picture() -> NSImage {
        let bitmap = contentView!.bitmap()
        return NSImage(size: contentView!.bounds.size, flipped: false) { bounds in
            NSColor.windowBackgroundColor.setFill()
            bounds.fill()
            bitmap.add(to: bounds)
            return true
        }
    }
}

private extension NSView {
    var descendants: [NSView] { subviews + subviews.flatMap(\.descendants) }

    /// At twice the size, for sharp screens.
    func bitmap() -> NSBitmapImageRep {
        let bitmap = NSBitmapImageRep.empty(bounds.size)
        cacheDisplay(in: bounds, to: bitmap)
        return bitmap
    }
}

private extension CALayer {
    func image(in colour: NSColor) -> CGImage? {
        guard let contents, CFGetTypeID(contents as CFTypeRef) == CGImage.typeID else { return nil }
        let image = contents as! CGImage, frame = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: frame)
        context?.setBlendMode(.sourceIn)
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance { context?.setFillColor(colour.cgColor) }
        context?.fill(frame)
        return context?.makeImage()
    }
}

private extension NSBitmapImageRep {
    /// Draws it over what's already there.
    func add(to frame: NSRect) {
        draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
    }

    static func empty(_ size: NSSize) -> NSBitmapImageRep {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.size = size
        return bitmap
    }
}

private extension NSImage {
    /// Adds the round corners, the thin edge, and the shadow that macOS gives a window.
    func save(to file: URL) throws {
        let margin: CGFloat = 32, frame = NSRect(x: margin, y: margin, width: size.width, height: size.height)
        let bitmap = NSBitmapImageRep.empty(.init(width: size.width + 2 * margin, height: size.height + 2 * margin))
        let shape = NSBezierPath(roundedRect: frame, xRadius: 16, yRadius: 16)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = .black.withAlphaComponent(0.3)
        shadow.shadowBlurRadius = 24
        shadow.shadowOffset = .init(width: 0, height: -8)
        shadow.set()
        NSColor.black.setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance { draw(in: frame) }
        NSGraphicsContext.restoreGraphicsState()
        NSColor.gray.withAlphaComponent(0.4).setStroke()
        shape.lineWidth = 0.5
        shape.stroke()
        NSGraphicsContext.restoreGraphicsState()
        try bitmap.representation(using: .png, properties: [:])!.write(to: file)
    }
}
