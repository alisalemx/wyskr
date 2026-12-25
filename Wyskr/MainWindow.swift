import SwiftUI
import WyskrCore

struct MainWindow: View {
    var body: some View {
        ServerQuestions { ProjectList() }
            .frame(minWidth: 480, minHeight: 320)
            .toolbar { AddMenu() }
    }
}

#Preview {
    MainWindow()
        .environment(ProjectStore())
        .environment(GitMonitor())
        .environment(ServerMonitor(store: ProjectStore()))
        .environment(ServerRunner(monitor: ServerMonitor(store: ProjectStore())))
}
