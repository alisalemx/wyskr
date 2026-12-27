import Carbon
import Observation

/// Asks macOS for the panel's shortcut and hears when it's pressed. macOS only tells it about those keys, so Wyskr never sees
/// what someone types and needs no permission.
@MainActor
@Observable
public final class ShortcutListener {
    /// Whether another app keeps the saved shortcut to itself, so it can't reach Wyskr.
    public private(set) var isTaken = false
    /// The keys it's listening for now.
    public private(set) var shortcut: PanelShortcut?

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var press: (() -> Void)?
    @ObservationIgnored private var hotKey: EventHotKeyRef?
    @ObservationIgnored private var handler: EventHandlerRef?
    /// While someone records new keys, so pressing the old ones doesn't open the panel.
    @ObservationIgnored public var isPaused = false {
        didSet { if isPaused != oldValue, press != nil { listen() } }
    }

    public init(settings: AppSettings) {
        self.settings = settings
    }

    /// Listens for the shortcut in Settings from now on, also after it changes. Without the menu bar icon there's no panel to open.
    public func start(press: @escaping () -> Void) {
        self.press = press
        if handler == nil {
            var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, listener in
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard let listener, id.signature == ShortcutListener.signature else { return OSStatus(eventNotHandledErr) }
                let found = Unmanaged<ShortcutListener>.fromOpaque(listener).takeUnretainedValue()
                // macOS calls this on the main thread.
                MainActor.assumeIsolated { found.press?() }
                return noErr
            }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        listen()
    }

    public func stop() {
        press = nil
        release()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    /// Why the keys can't be the shortcut, or nil when they can.
    public func problem(with shortcut: PanelShortcut) -> PanelShortcut.Problem? {
        shortcut.problem() ?? (Self.isKeptByAnotherApp(shortcut) ? .usedByAnotherApp : nil)
    }

    private func listen() {
        release()
        shortcut = withObservationTracking {
            isPaused || !settings.place.isInMenuBar ? nil : settings.panelShortcut
        } onChange: { [weak self] in
            // It's called right before the change.
            Task { @MainActor in
                guard let self, self.press != nil else { return }
                self.listen()
            }
        }
        guard let shortcut else { return }
        isTaken = Self.isKeptByAnotherApp(shortcut)
        // Shared, because keeping the keys to itself would silently break another app's shortcut.
        hotKey = Self.register(shortcut, options: kEventHotKeyNoOptions)
    }

    private func release() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        shortcut = nil
        isTaken = false
    }

    /// macOS only says so about an app that asked for the keys to itself. Most apps share them, and then a press reaches both.
    private static func isKeptByAnotherApp(_ shortcut: PanelShortcut) -> Bool {
        guard let hotKey = register(shortcut, options: kEventHotKeyExclusive) else { return true }
        UnregisterEventHotKey(hotKey)
        return false
    }

    private static func register(_ shortcut: PanelShortcut, options: Int) -> EventHotKeyRef? {
        var hotKey: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(shortcut.key), UInt32(shortcut.modifiers.rawValue), EventHotKeyID(signature: signature, id: 1),
                                         GetApplicationEventTarget(), OptionBits(options), &hotKey)
        return status == noErr ? hotKey : nil
    }

    /// "Wysk", which tells Wyskr's shortcut apart from any other.
    nonisolated private static let signature: OSType = 0x5779_736B
}
