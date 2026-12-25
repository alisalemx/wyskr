import AppKit
import SwiftUI

struct MenuBarPanel: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            ContentUnavailableView("No projects yet", systemImage: "folder")
                .frame(height: 200)

            Divider()

            HStack {
                Button("Open Whisker") {
                    openWindow(id: WhiskerApp.windowID)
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
}
