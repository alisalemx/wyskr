import SwiftUI

/// The cat in the menu bar. It sleeps when nothing is running and wakes up when a server is.
struct MenuBarIcon: View {
    let isServerRunning: Bool

    var body: some View {
        Image(isServerRunning ? .menuBarAwake : .menuBarAsleep)
            .accessibilityLabel(isServerRunning ? "Wyskr, a server is running" : "Wyskr, no servers running")
    }
}

#Preview {
    HStack {
        MenuBarIcon(isServerRunning: false)
        MenuBarIcon(isServerRunning: true)
    }
    .padding()
}
