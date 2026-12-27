import SwiftUI
import WyskrCore

/// Opens the page of the newer version in the browser. There's no button when there's nothing newer.
struct UpdateButton: View {
    var closePanel: DismissAction?

    @Environment(UpdateMonitor.self) private var updates
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let version = updates.newVersion {
            Button("Get Wyskr \(version.description)") {
                closePanel?()
                openURL(version.page)
            }
            .help("Opens \(version.page.absoluteString)")
        }
    }
}
