import SwiftUI
import WyskrCore

/// Shows at a glance whether a project is synced. Every mark sits in a soft circle: green for synced, and grey for everyday
/// work or when Wyskr can't tell. Yellow is only for a branch and its remote that have gone separate ways, and red stays for
/// a server that closed.
struct SyncMarks: View {
    let state: GitState?
    var size: CGFloat = 18

    var body: some View {
        HStack(spacing: 4) {
            if let state {
                ForEach(state.marks(), id: \.self) { MarkIcon(mark: $0, size: size) }
            } else {
                CirclePlaceholder(size: size)
            }
        }
    }
}

private struct MarkIcon: View {
    let mark: SyncMark
    let size: CGFloat

    /// Increased on a selected row that's filled with the accent colour, where the marks' own colours are hard to see.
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
        default: 0.56
        }
    }

    private var isSelected: Bool { backgroundProminence == .increased }

    private var ink: AnyShapeStyle {
        if isSelected { return mark == .aheadAndBehind ? AnyShapeStyle(.black.opacity(0.75)) : AnyShapeStyle(.primary) }
        return switch mark {
        case .synced: AnyShapeStyle(Color(.synced))
        case .aheadAndBehind: AnyShapeStyle(Color(.warning))
        case .changes, .ahead, .behind, .noRemoteBranch: AnyShapeStyle(.primary.opacity(0.7))
        case .oldFetch, .unknown: AnyShapeStyle(.secondary)
        }
    }

    private var fill: AnyShapeStyle {
        switch mark {
        case .synced where !isSelected: AnyShapeStyle(Color(.synced).opacity(0.18))
        // See-through yellow turns green over the teal of a selected row, so there it's mixed with white instead.
        case .aheadAndBehind: isSelected ? AnyShapeStyle(Color.yellow.mix(with: .white, by: 0.55)) : AnyShapeStyle(.yellow.opacity(0.25))
        default: AnyShapeStyle(.quaternary)
        }
    }
}

/// The line under a project's name in the panel and the window's list. There's always one, so the rows stay the same height.
struct StatusLine: View {
    let state: GitState?

    static let placeholderWidth: CGFloat = 150

    var body: some View {
        switch state {
        case .status(let status)?: StatusWords(status: status)
        case let state?: Text(state.summary)
        case nil: TextPlaceholder(text: "Reading Git…", width: Self.placeholderWidth)
        }
    }
}

/// The status in one line, with what needs attention darker than the rest. It uses the longest wording that fits.
private struct StatusWords: View {
    let status: GitStatus

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(GitStatus.Length.allCases, id: \.self) { line($0) }
        }
    }

    private func line(_ length: GitStatus.Length) -> Text {
        let parts = status.words(length).map { Text($0.text).foregroundStyle($0.needsAttention ? .primary : .secondary) }
        return parts.dropFirst().reduce(parts[0]) { Text("\($0) · \($1)") }
    }
}
