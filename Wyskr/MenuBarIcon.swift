import SwiftUI
import WyskrCore

/// The cat in the menu bar. It sleeps when nothing is running and wakes up when a server is.
struct MenuBarIcon: View {
    @Environment(ServerMonitor.self) private var monitor
    @Environment(RightClickMenu.self) private var rightClickMenu
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Image(monitor.isAnyRunning ? .menuBarAwake : .menuBarAsleep)
            .accessibilityLabel(monitor.isAnyRunning ? "Wyskr, a server is running" : "Wyskr, no servers running")
            .onAppear { rightClickMenu.start(items: AppItems(openWindow: openWindow, openSettings: openSettings)) }
    }
}

#Preview {
    MenuBarIcon()
        .environment(ServerMonitor(store: ProjectStore()))
        .environment(RightClickMenu())
        .padding()
}
