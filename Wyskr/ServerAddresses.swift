import SwiftUI
import WyskrCore

/// The addresses of a project's running servers, each a link that opens in the browser.
struct ServerAddresses: View {
    let project: Project

    @Environment(ServerMonitor.self) private var monitor

    var body: some View {
        VStack(alignment: .trailing) {
            ForEach(monitor.servers(in: project)) { server in
                ForEach(server.addresses, id: \.self) { address in
                    if let url = address.url {
                        Link(address.text, destination: url)
                            .help("\(server.program) in \((server.folder as NSString).abbreviatingWithTildeInPath)")
                    }
                }
            }
        }
        .font(.callout.monospacedDigit())
        .lineLimit(1)
        .fixedSize()
    }
}
