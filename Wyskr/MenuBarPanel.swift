import AppKit
import SwiftUI
import WyskrCore

struct MenuBarPanel: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            ServerQuestions { ProjectList() }
                .frame(height: 200)

            Divider()

            HStack {
                Button("Open Wyskr") {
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
