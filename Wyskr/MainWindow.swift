import SwiftUI

struct MainWindow: View {
    var body: some View {
        ContentUnavailableView("No projects yet", systemImage: "folder")
            .frame(minWidth: 480, minHeight: 320)
    }
}

#Preview {
    MainWindow()
}
