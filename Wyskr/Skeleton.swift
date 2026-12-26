import SwiftUI
import WyskrCore

/// How long the first reading has been going on, which decides what stands in for whatever isn't known yet.
enum LoadingPhase {
    /// It just started. The room is kept but nothing shows, so quick loading never flashes.
    case quiet
    /// Grey shapes stand in for what's missing.
    case skeleton
    /// It's taking long, so words say what Wyskr is waiting for.
    case slow
}

extension EnvironmentValues {
    @Entry var loadingPhase = LoadingPhase.quiet
}

extension View {
    /// Tells the placeholders inside how long loading has taken. Only a first reading counts, never a later refresh.
    func tracksLoading() -> some View { modifier(TracksLoading()) }
}

private struct TracksLoading: ViewModifier {
    @Environment(ProjectStore.self) private var store
    @Environment(GitMonitor.self) private var git
    @Environment(ServerMonitor.self) private var servers

    @State private var phase = LoadingPhase.quiet

    func body(content: Content) -> some View {
        let isLoading = !store.hasSearched
            || store.projects.contains { git.state(of: $0) == nil || !servers.hasLooked(at: $0) }
        content
            .environment(\.loadingPhase, phase)
            .task(id: isLoading) {
                phase = .quiet
                guard isLoading, await wait(.milliseconds(300)) else { return }
                phase = .skeleton
                guard await wait(.seconds(5)) else { return }
                phase = .slow
            }
    }

    /// False when loading finished first.
    private func wait(_ duration: Duration) async -> Bool {
        (try? await Task.sleep(for: duration)) != nil
    }
}

/// A line of text that isn't known yet: a grey bar as tall as the text's line, then words when it takes long.
struct TextPlaceholder: View {
    /// What VoiceOver says, and what shows when it takes long. Without words, the bar stays.
    let text: String
    let width: CGFloat

    @Environment(\.loadingPhase) private var phase

    var body: some View {
        let showsWords = phase == .slow && !text.isEmpty
        // A space is as tall as the words that come later.
        Text(showsWords ? text : " ")
            .frame(maxWidth: showsWords ? nil : width, alignment: .leading)
            .overlay {
                if !showsWords {
                    RoundedRectangle(cornerRadius: 4).fill(.quaternary).frame(height: 8).modifier(Breathing())
                }
            }
            .accessibilityElement()
            .accessibilityLabel(text)
    }
}

/// A round button or mark that isn't known yet.
struct CirclePlaceholder: View {
    let size: CGFloat

    var body: some View {
        Circle().fill(.quaternary).frame(width: size, height: size).modifier(Breathing())
            .accessibilityHidden(true)
    }
}

/// Fades a placeholder in, then dims and brightens it a little every four seconds. All of them follow the clock, so they stay in step.
private struct Breathing: ViewModifier {
    @Environment(\.loadingPhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isStill = reduceMotion || phase != .skeleton
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { timeline in
            content.opacity(isStill ? 1 : 0.9 + 0.1 * cos(timeline.date.timeIntervalSinceReferenceDate * .pi / 2))
        }
        .opacity(phase == .quiet ? 0 : 1)
        .animation(.easeOut(duration: 0.3), value: phase == .quiet)
    }
}

/// Stands in for the projects while the parent folders are searched. `Row` is laid out like a real project's row.
struct ProjectPlaceholders<Row: View>: View {
    @ViewBuilder let row: (_ nameWidth: CGFloat) -> Row

    @Environment(ProjectStore.self) private var store
    @Environment(\.loadingPhase) private var phase

    private static var nameWidths: [CGFloat] { [110, 80, 130, 95, 120] }

    var body: some View {
        if !store.hasSearched {
            if store.projects.isEmpty {
                // The rows stay when it takes long, and the heading says why.
                ForEach(Self.nameWidths, id: \.self) { row($0).accessibilityHidden(true) }
            } else if phase == .slow {
                // Only words, because rows would make a list that's already there grow and shrink again.
                Text("Looking for more projects…")
                    .foregroundStyle(.secondary)
                    .help(store.parentFolders.map(\.displayPath).joined(separator: "\n"))
            }
        }
    }
}

/// The name and status of a project that isn't known yet.
struct ProjectTitlePlaceholder: View {
    let nameWidth: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            TextPlaceholder(text: "", width: nameWidth)
            TextPlaceholder(text: "", width: StatusLine.placeholderWidth).font(.subheadline)
        }
    }
}
