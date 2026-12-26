import SwiftUI
import WyskrCore

/// Shows at a glance whether a project is synced. A green tick for synced and a grey symbol for everyday work each sit in a
/// grey circle, and a grey symbol without one means Wyskr can't tell. Yellow is only for a branch and its remote that have
/// gone separate ways, and red stays for a server that closed.
struct SyncMarks: View {
    let state: GitState?
    var size: CGFloat = 18

    var body: some View {
        HStack(spacing: 4) {
            ForEach(state?.marks() ?? [], id: \.self) { MarkIcon(mark: $0, size: size) }
        }
    }
}

private struct MarkIcon: View {
    let mark: SyncMark
    let size: CGFloat

    /// Increased on a selected row that's filled with the accent colour, where green and grey are hard to see.
    @Environment(\.backgroundProminence) private var backgroundProminence

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * scale, weight: mark == .noRemoteBranch ? .semibold : .bold))
            .foregroundStyle(ink)
            .frame(width: size, height: size)
            .background(fill, in: .circle)
            .help(mark.text)
            .accessibilityLabel(mark.text)
    }

    private var symbol: String {
        switch mark {
        case .synced: "checkmark"
        case .changes: "pencil"
        case .ahead: "arrow.up"
        case .behind: "arrow.down"
        case .aheadAndBehind: "arrow.up.arrow.down"
        case .noRemoteBranch: "icloud.slash"
        case .oldFetch: "clock"
        case .unknown: "questionmark"
        }
    }

    /// The symbols fill their boxes differently, so each gets the size that looks even.
    private var scale: CGFloat {
        switch mark {
        case .synced: 0.6
        case .aheadAndBehind: 0.5
        case .noRemoteBranch: 0.58
        case .changes: 0.62
        // Without a circle, these are the whole mark.
        case .oldFetch: 0.74
        case .unknown: 0.68
        default: 0.56
        }
    }

    private var ink: AnyShapeStyle {
        switch mark {
        case .synced: backgroundProminence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(Color(.synced))
        case .aheadAndBehind: AnyShapeStyle(.black)
        case .changes, .ahead, .behind, .noRemoteBranch: AnyShapeStyle(.primary.opacity(backgroundProminence == .increased ? 1 : 0.7))
        case .oldFetch, .unknown: AnyShapeStyle(.secondary)
        }
    }

    private var fill: AnyShapeStyle {
        switch mark {
        case .aheadAndBehind: AnyShapeStyle(.yellow)
        case .synced, .changes, .ahead, .behind, .noRemoteBranch: AnyShapeStyle(.quaternary)
        case .oldFetch, .unknown: AnyShapeStyle(.clear)
        }
    }
}

/// The status in one line, with what needs attention darker than the rest. The counts turn into arrows when it's too long.
struct StatusWords: View {
    let status: GitStatus

    var body: some View {
        ViewThatFits(in: .horizontal) {
            line(short: false)
            line(short: true)
        }
    }

    private func line(short: Bool) -> Text {
        let parts = status.words(short: short).map { Text($0.text).foregroundStyle($0.needsAttention ? .primary : .secondary) }
        return parts.dropFirst().reduce(parts[0]) { Text("\($0) · \($1)") }
    }
}
