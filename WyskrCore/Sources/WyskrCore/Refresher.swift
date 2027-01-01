import Foundation
import Observation

/// Brings everything in the list up to date when the person asks, instead of at the next turn. The panel and the window
/// share it, so a click in one shows in the other, and there's never more than one refresh at a time.
@MainActor
@Observable
public final class Refresher {
    public enum Phase: Sendable {
        case idle, working, done
        /// Everything on this Mac is up to date, but GitHub didn't answer or couldn't be asked.
        case doneWithoutGitHub
    }

    public private(set) var phase = Phase.idle

    /// A refresh usually takes less than half a second, and that's too short to see that anything happened.
    private static let shortest: Duration = .milliseconds(800)

    @ObservationIgnored private let store: ProjectStore
    @ObservationIgnored private let git: GitMonitor
    @ObservationIgnored private let servers: ServerMonitor
    @ObservationIgnored private var reset: Task<Void, Never>?

    public init(store: ProjectStore, git: GitMonitor, servers: ServerMonitor) {
        self.store = store
        self.git = git
        self.servers = servers
    }

    /// Looks for new projects, then reads every project's Git status and looks for running servers. It does nothing while
    /// another refresh is running.
    public func refresh() async {
        guard phase != .working else { return }
        reset?.cancel()
        phase = .working
        let end = ContinuousClock.now + Self.shortest
        await store.refresh()
        async let look: Void = servers.look()
        let reachedGitHub = await git.refreshNow(store.projects)
        await look
        try? await Task.sleep(until: end)
        phase = reachedGitHub ? .done : .doneWithoutGitHub
        reset = Task {
            // Words take longer to read than a tick.
            try? await Task.sleep(for: reachedGitHub ? .seconds(1.5) : .seconds(4))
            if !Task.isCancelled { phase = .idle }
        }
    }
}
