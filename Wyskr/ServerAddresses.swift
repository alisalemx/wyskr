import SwiftUI
import WyskrCore

/// A server's addresses, each a link that opens in the browser.
struct ServerAddresses: View {
    let server: DevServer

    var body: some View {
        VStack(alignment: .trailing) {
            ForEach(server.addresses, id: \.self) { address in
                if let url = address.url {
                    Link(address.text, destination: url)
                        // The Mac's own link colour, because the accent colour is too dark to read as text in dark mode.
                        .foregroundStyle(Color(nsColor: .linkColor))
                        .help("\(server.program) in \((server.folder as NSString).abbreviatingWithTildeInPath)")
                }
            }
        }
        .font(.callout.monospacedDigit())
        .lineLimit(1)
    }
}
