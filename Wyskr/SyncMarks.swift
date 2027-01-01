import SwiftUI
import WyskrCore

/// Shows at a glance whether a project is synced. Every mark sits in a soft circle: green for synced, and grey for everyday
/// work or when Wyskr can't tell. Yellow is only for a branch and its remote that have gone separate ways, and red stays for
/// a server that closed.
struct SyncMarks: View {
    let state: GitState?
    var size: CGFloat = 18
    /// What Wyskr is doing for the project, which a ring around the last mark shows.
    var work: GitMonitor.Work?

    var body: some View {
        // Leaves room for the line around a mark, so two marks don't move apart when it shows.
        HStack(spacing: 6) {
            if let state {
                let marks = state.marks()
                ForEach(marks, id: \.self) { mark in
                    MarkIcon(mark: mark, size: size).overlay { WorkRing(work: mark == marks.last ? work : nil, size: size) }
                }
            } else {
                CirclePlaceholder(size: size)
            }
        }
    }
}

extension GitMonitor.Work {
    var text: String {
        switch self {
        case .checkingGitHub: "Checking GitHub…"
        case .readingGit: "Reading Git…"
        }
    }
}

/// Goes around a mark while Wyskr is busy with its project. It's drawn outside the mark, so the mark stays readable and
/// nothing moves. It's thin and fades out behind itself, because a check often covers most of the list. With Reduce Motion
/// on, it's a dotted ring that stays still.
private struct WorkRing: View {
    let work: GitMonitor.Work?
    let size: CGFloat

    private static let gap: CGFloat = 2.5
    /// Clear where the line starts and solid by the time it ends. The rest only has to cover the line's round end.
    private static let tail = AngularGradient(stops: [
        .init(color: .clear, location: 0), .init(color: .black, location: 0.25),
        .init(color: .black, location: 0.5), .init(color: .clear, location: 0.6),
    ], center: .center)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let work {
                // All of them follow the clock, so they turn together.
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
                    let turn = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) / 2
                    Circle()
                        .trim(from: 0, to: reduceMotion ? 1 : 0.3)
                        .stroke(.primary.opacity(0.5), style: StrokeStyle(lineWidth: 1.25, lineCap: .round, dash: reduceMotion ? dots : []))
                        .mask { if reduceMotion { Rectangle().padding(-2) } else { Self.tail.padding(-2) } }
                        .rotationEffect(.degrees(reduceMotion ? 0 : turn * 360))
                }
                .padding(-Self.gap)
                .help(work.text)
                .accessibilityElement()
                .accessibilityLabel(work.text)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: work)
    }

    /// Twelve of them, evenly around the ring.
    private var dots: [CGFloat] {
        let step = (size + 2 * Self.gap) * .pi / 12
        return [step * 0.2, step * 0.8]
    }
}

/// Says what Wyskr is busy with, or that GitHub couldn't be checked when the person asked, in room that's empty the rest of the time.
struct WorkNote: View {
    let work: GitMonitor.Work?

    @Environment(Refresher.self) private var refresher

    var body: some View {
        let text = work?.text ?? refresher.phase.note
        ZStack(alignment: .trailing) {
            if let text {
                Text(text).font(.subheadline).foregroundStyle(.secondary).lineLimit(1).transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: text)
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
