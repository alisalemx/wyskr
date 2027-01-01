import SwiftUI
import WyskrCore

/// Reads every project's Git status and looks for running servers right away. A spinner takes the arrow's place while Wyskr is
/// working, and then a tick for a moment, because often nothing in the list changes.
struct RefreshButton: View {
    @Environment(Refresher.self) private var refresher

    var body: some View {
        let phase = refresher.phase
        Button {
            Task {
                await refresher.refresh()
                // VoiceOver can't see the tick.
                AccessibilityNotification.Announcement(refresher.phase.note ?? "Refreshed").post()
            }
        } label: {
            Label {
                Text("Refresh")
            } icon: {
                RefreshArrow(isWorking: phase == .working, result: phase.result)
                    // Room for the widest symbol.
                    .frame(width: 16)
            }
        }
        .disabled(phase == .working)
        .help(phase.note ?? "Refresh projects and servers")
        .accessibilityValue(phase == .working ? "Refreshing…" : "")
    }
}

extension Refresher.Phase {
    /// What takes the arrow's place for a moment.
    fileprivate var result: String? {
        switch self {
        case .idle, .working: nil
        case .done: "checkmark"
        case .doneWithoutGitHub: "exclamationmark.circle"
        }
    }

    /// What went wrong, for the place that says "Checking GitHub…" before that.
    var note: String? { self == .doneWithoutGitHub ? "Couldn’t check GitHub" : nil }
}
