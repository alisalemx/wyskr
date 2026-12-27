import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WyskrCore

/// The browsers on this Mac, and a way to open an address in one. The tests bring their own, so they never open a real one.
struct Browsers: Sendable {
    /// The Mac's own choice, which the person can change in System Settings at any time.
    var standard: @MainActor @Sendable () -> Browser?
    var installed: @MainActor @Sendable () -> [Browser]
    /// Opens it in the Mac's default browser when there's no other.
    var open: @MainActor @Sendable (URL, Browser?) -> Void

    /// Opens a server's address in the browser the person picked, or the default one when that isn't on this Mac.
    @MainActor func open(_ address: URL, choice: Browser?) {
        open(address, installed().first { $0.id == choice?.id })
    }
}

extension Browsers {
    static let onThisMac = Browsers(
        standard: { NSWorkspace.shared.urlForApplication(toOpen: anyAddress).flatMap { browser(at: $0) } },
        installed: { apps().map(\.browser) },
        open: { address, browser in
            guard let browser, let app = apps().first(where: { $0.browser.id == browser.id })?.url else {
                NSWorkspace.shared.open(address)
                return
            }
            NSWorkspace.shared.open([address], withApplicationAt: app, configuration: .init()) { _, error in
                // Like when the browser is damaged. The address should still open somewhere.
                if error != nil { Task { @MainActor in _ = NSWorkspace.shared.open(address) } }
            }
        }
    )

    private static let anyAddress = URL(string: "http://localhost")!

    @MainActor private static func apps() -> [(browser: Browser, url: URL)] {
        // Some apps that aren't browsers take web addresses too, like a terminal, but those don't open web pages.
        let openPages = Set(NSWorkspace.shared.urlsForApplications(toOpen: .html))
        var ids = Set<String>()
        return NSWorkspace.shared.urlsForApplications(toOpen: anyAddress)
            .filter { openPages.contains($0) && isForPeople($0) }
            // macOS lists the copy it prefers first.
            .compactMap { url in browser(at: url).map { ($0, url) } }
            .filter { ids.insert($0.0.id).inserted }
            .sorted { $0.0.name.localizedStandardCompare($1.0.name) == .orderedAscending }
    }

    /// Leaves out browsers in hidden folders and caches, which are there for automated tests, and any in the Trash.
    static func isForPeople(_ app: URL) -> Bool {
        !app.pathComponents.contains { $0.hasPrefix(".") } && !app.path.contains("/Library/Caches/")
    }

    @MainActor private static func browser(at app: URL) -> Browser? {
        guard let id = Bundle(url: app)?.bundleIdentifier else { return nil }
        let name = FileManager.default.displayName(atPath: app.path)
        return Browser(id: id, name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name)
    }
}

extension EnvironmentValues {
    @Entry var browsers = Browsers.onThisMac
}

/// The choice of browser for the servers' addresses.
struct AddressBrowser: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.browsers) private var browsers
    @State private var installed: [Browser] = []
    @State private var standard: Browser?

    var body: some View {
        Picker(selection: Binding { settings.browser?.id } set: { pick($0) }) {
            Text(standard.map { "Default (\($0.name))" } ?? "Default").tag(String?.none)
            Divider()
            ForEach(installed) { Text($0.name).tag(Optional($0.id)) }
            if let missing { Text("\(missing.name) (not installed)").tag(Optional(missing.id)) }
        } label: {
            Text("Open server addresses in")
            if let missing { Text("\(missing.name) isn’t on this Mac, so they open in \(standard?.name ?? "the default browser").") }
        }
        .onAppear(perform: look)
        // Someone may have just installed a browser, or changed the default in System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in look() }
    }

    /// The browser that was picked, when it's no longer here. It stays the choice, so it works again once it's back.
    private var missing: Browser? {
        // Nothing is missing before the first look.
        guard !installed.isEmpty, let choice = settings.browser else { return nil }
        return installed.contains { $0.id == choice.id } ? nil : choice
    }

    private func pick(_ id: String?) {
        // Picking the one that's gone again keeps it.
        if id != settings.browser?.id { settings.browser = installed.first { $0.id == id } }
    }

    private func look() {
        installed = browsers.installed()
        standard = browsers.standard()
    }
}
