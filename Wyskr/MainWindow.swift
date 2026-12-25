import SwiftUI
import WyskrCore

struct MainWindow: View {
    var body: some View {
        ProjectList()
            .frame(minWidth: 480, minHeight: 320)
    }
}

#Preview {
    MainWindow()
        .environment(ProjectStore())
        .environment(ServerMonitor(store: ProjectStore()))
}
