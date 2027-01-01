import SwiftUI
import WyskrCore

/// Reads every project's Git status and looks for running servers right away. Its arrow turns while Wyskr is working, and a
/// tick takes its place for a moment after, because often nothing in the list changes.
struct RefreshButton: View {
    @Environment(Refresher.self) private var refresher
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                ZStack {
                    // Two images, because one that changes its symbol while it turns shows the tick at an angle.
                    if let result = phase.result {
                        Image(systemName: result).transition(.opacity)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            // With Reduce Motion on, it's only grey while Wyskr is working.
                            .symbolEffect(.rotate, options: .repeat(.continuous), isActive: phase == .working && !reduceMotion)
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: phase)
                // The symbols have different widths, and the button mustn't change with them.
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
