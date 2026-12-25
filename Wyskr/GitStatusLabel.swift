import SwiftUI
import WyskrCore

/// A project's branch, uncommitted changes, and how it compares with the remote. A plain stand-in until the layout is designed.
struct GitStatusLabel: View {
    let project: Project

    @Environment(GitMonitor.self) private var git

    var body: some View {
        VStack(alignment: .leading) {
            if let state = git.state(of: project) {
                Text(state.summary)
                    .truncationMode(.middle)
                if case .status(let status) = state {
                    // Redraws every minute, so "5 minutes ago" stays true.
                    TimelineView(.everyMinute) { _ in
                        Text(remote(status))
                    }
                    .help(help(status))
                }
            } else {
                Text("Reading Git…")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func remote(_ status: GitStatus) -> String {
        guard case .compared = status.remote else { return status.remoteText }
        guard let date = status.lastFetch else { return "\(status.remoteText) · last fetch unknown" }
        let time = date.timeIntervalSinceNow > -60 ? "just now" : date.formatted(.relative(presentation: .numeric))
        return "\(status.remoteText) · last fetched \(time)"
    }

    private func help(_ status: GitStatus) -> String {
        guard case .compared(let upstream, _, _) = status.remote else { return "" }
        return "Compared with \(upstream) as it was at the last fetch. Wyskr never fetches, so newer commits don’t show here."
    }
}
