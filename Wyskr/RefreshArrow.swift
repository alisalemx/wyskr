import SwiftUI

/// The icon in every refresh button, so all of them look and move the same: an arrow, the Mac's own spinner while Wyskr
/// works, and a result for a moment when there's one to show. Each blurs into the next.
struct RefreshArrow: View {
    let isWorking: Bool
    /// The symbol that takes the arrow's place.
    var result: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // With Reduce Motion on, the arrow stays and is only grey, because its button is off.
        let showsSpinner = isWorking && !reduceMotion
        // A clear arrow always sets the size, so nothing moves when another icon takes its place. It isn't `hidden()`, because
        // the window's toolbar then finds no image in the button, and moves it away from **+**.
        arrow.opacity(0).accessibilityHidden(true).overlay {
            ZStack {
                if let result {
                    Image(systemName: result).id(result).transition(change)
                } else if showsSpinner {
                    // The button itself tells VoiceOver what's going on.
                    ProgressView().controlSize(.small).accessibilityHidden(true).transition(change)
                } else {
                    arrow.transition(change)
                }
            }
            .fixedSize()
            .animation(reduceMotion ? .easeOut(duration: 0.2) : .smooth(duration: 0.35), value: showsSpinner)
            .animation(reduceMotion ? .easeOut(duration: 0.2) : .smooth(duration: 0.35), value: result)
        }
    }

    private var arrow: some View { Image(systemName: "arrow.clockwise") }

    private var change: AnyTransition {
        // Without the blur, the old icon leaves at once. The arrow is no longer grey by then and would flash behind the tick.
        reduceMotion ? .asymmetric(insertion: .opacity, removal: .identity) : .init(.blurReplace)
    }
}
