// Opens the menu bar panel of a running Whisker and lists its windows, without bringing it to the front.
// Usage: swift look.swift <process ID>
import AppKit
import ApplicationServices

guard CommandLine.arguments.count == 2, let pid = Int32(CommandLine.arguments[1]) else {
    fatalError("Usage: swift look.swift <process ID>")
}

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    AXUIElementCopyAttributeValue(element, name as CFString, &value)
    return value
}

if !AXIsProcessTrusted() {
    print("No Accessibility permission, so the panel can't be opened from here.")
} else if let bar = attribute(AXUIElementCreateApplication(pid), "AXExtrasMenuBar"),
          let item = (attribute(bar as! AXUIElement, "AXChildren") as? [AXUIElement])?.first {
    AXUIElementPerformAction(item, "AXPress" as CFString)
    Thread.sleep(forTimeInterval: 1)
} else {
    print("No menu bar icon found.")
}

print("App in front:", NSWorkspace.shared.frontmostApplication?.localizedName ?? "none")
let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
for window in windows where window[kCGWindowOwnerPID as String] as? Int32 == pid {
    let layer = window[kCGWindowLayer as String] as? Int ?? 0
    print(layer == 0 ? "window:" : "panel:", window[kCGWindowNumber as String] ?? "?")
}
