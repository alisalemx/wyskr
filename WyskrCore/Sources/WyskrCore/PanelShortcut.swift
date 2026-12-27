import Carbon
import Foundation

/// The keys that open the menu bar panel from any app. A key is where it sits on the keyboard, so the shortcut works the same
/// while someone types in Arabic or any other language.
public struct PanelShortcut: Equatable, Sendable {
    public struct Modifiers: OptionSet, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        // macOS's own numbers for them.
        public static let command = Self(rawValue: cmdKey)
        public static let shift = Self(rawValue: shiftKey)
        public static let option = Self(rawValue: optionKey)
        public static let control = Self(rawValue: controlKey)
    }

    /// Why the keys can't be the shortcut.
    public enum Problem: Error, Equatable, Sendable {
        /// One key with ⌘, ⌃, or ⌥ already does something in most apps, like ⌘C, and would stop doing it.
        case needsTwoModifiers
        case usedByMacOS
        case usedByAnotherApp
    }

    public let key: Int
    public let modifiers: Modifiers

    public init(key: Int, modifiers: Modifiers) {
        self.key = key
        self.modifiers = modifiers
    }

    /// What's wrong with the keys themselves. Whether another app has them is only known by asking macOS for them.
    public func problem(macOS: Set<[Int]> = Self.usedByMacOS()) -> Problem? {
        if Self.functionKeys[key] == nil, modifiers.intersection([.command, .control, .option]).rawValue.nonzeroBitCount < 2 { return .needsTwoModifiers }
        return macOS.contains([key, modifiers.rawValue]) ? .usedByMacOS : nil
    }

    /// The shortcuts that are on in System Settings, and a few that macOS leaves out of its own list.
    public static func usedByMacOS() -> Set<[Int]> {
        var list: Unmanaged<CFArray>?
        CopySymbolicHotKeys(&list)
        let listed = (list?.takeRetainedValue() as? [[String: Any]] ?? []).compactMap { entry -> [Int]? in
            guard entry[kHISymbolicHotKeyEnabled as String] as? Bool == true,
                  let key = entry[kHISymbolicHotKeyCode as String] as? Int,
                  let modifiers = entry[kHISymbolicHotKeyModifiers as String] as? Int else { return nil }
            return [key, modifiers]
        }
        return Set(listed + [
            [kVK_ANSI_Q, cmdKey | controlKey], // Lock the screen
            [kVK_ANSI_Q, cmdKey | optionKey | shiftKey], // Log out
            [kVK_ANSI_F, cmdKey | controlKey], // Full screen
        ])
    }

    /// How a Mac menu writes it, like "⌃⌘W".
    @MainActor public var text: String {
        let signs: [(Modifiers, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return signs.filter { modifiers.contains($0.0) }.map(\.1).joined() + keyName
    }

    /// The same in words, because VoiceOver can skip the signs.
    @MainActor public var spokenText: String {
        let words: [(Modifiers, String)] = [(.control, "Control"), (.option, "Option"), (.shift, "Shift"), (.command, "Command")]
        return (words.filter { modifiers.contains($0.0) }.map(\.1) + [Self.spokenKeys[key] ?? keyName]).joined(separator: "-")
    }

    @MainActor private var keyName: String {
        Self.functionKeys[key] ?? Self.namedKeys[key] ?? Self.character(of: key) ?? "Key \(key)"
    }

    /// What's printed on the key, in the person's own layout or, when that isn't Latin, the one macOS uses for shortcuts.
    @MainActor private static func character(of key: Int) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0, length = 0, characters = [UniChar](repeating: 0, count: 4)
        let status = layout.withUnsafeBytes {
            UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(key), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length, &characters)
        }
        let name = String(utf16CodeUnits: characters, count: length).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return status == noErr && !name.isEmpty ? name.uppercased() : nil
    }

    private static let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
        kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]

    private static let namedKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌤", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    ]

    private static let spokenKeys: [Int: String] = [
        kVK_Return: "Return", kVK_ANSI_KeypadEnter: "Enter", kVK_Tab: "Tab", kVK_Delete: "Delete", kVK_ForwardDelete: "Forward Delete", kVK_Escape: "Escape",
        kVK_LeftArrow: "Left Arrow", kVK_RightArrow: "Right Arrow", kVK_UpArrow: "Up Arrow", kVK_DownArrow: "Down Arrow",
        kVK_Home: "Home", kVK_End: "End", kVK_PageUp: "Page Up", kVK_PageDown: "Page Down",
    ]
}
