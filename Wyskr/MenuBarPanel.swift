import AppKit
import SwiftUI
import WyskrCore

struct MenuBarPanel: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ServerQuestions { ProjectList() }
                // Tall enough for a whole question about stopping a server, so nothing in it is cut off.
                .frame(height: 320)

            Divider()

            HStack {
                Button("Open Wyskr") {
                    // The panel floats above every window, so it would cover the one it opens.
                    dismiss()
                    openWindow(id: WyskrApp.windowID)
                    NSApp.activate()
                }
                Spacer()
                Button("Quit") {
                    NSApp.terminate(nil)
                }
            }
            .padding(12)
        }
        .frame(width: 320)
    }
}

#Preview {
    MenuBarPanel()
        .environment(ProjectStore())
        .environment(GitMonitor())
        .environment(ServerMonitor(store: ProjectStore()))
        .environment(ServerRunner(monitor: ServerMonitor(store: ProjectStore())))
}
