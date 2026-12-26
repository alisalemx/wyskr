import AppKit
import SwiftUI

/// The About window: what Wyskr is, which version, and who made it.
struct AboutView: View {
    static let windowID = "about"

    private let company = URL(string: "https://fluffypixel.ca")!
    private let source = URL(string: "https://github.com/alisalemx/wyskr")!

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)
            Text("Wyskr")
                .font(.title.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 8)
            Text("Version \(Self.version)")
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(.top, 2)
            Text("Shows the Git status of your projects, and starts and stops their dev servers.")
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
            Link("View on GitHub", destination: source)
                .foregroundStyle(Color(.linkTeal))
                .help(source.absoluteString)
                .padding(.top, 12)

            Divider().padding(.vertical, 20)

            Link(destination: company) {
                VStack(spacing: 10) {
                    // 15 by 5 pixels, so each one is 5 points and its edges stay sharp.
                    Image(.fluffyPixel)
                        .resizable()
                        .frame(width: 75, height: 25)
                        .accessibilityHidden(true)
                    Text("Made by Fluffy Pixel")
                }
                .contentShape(.rect)
            }
            .foregroundStyle(Color(.linkTeal))
            .help(company.absoluteString)
        }
        .padding(.horizontal, 32)
        .padding(.top, 8)
        .padding(.bottom, 24)
        .frame(width: 300)
        .windowMinimizeBehavior(.disabled)
    }

    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
}

/// Opens the About window, from the app's own menu or from the window's gear button.
struct AboutButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("About Wyskr") { openWindow(id: AboutView.windowID) }
    }
}
