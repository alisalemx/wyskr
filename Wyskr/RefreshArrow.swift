import SwiftUI

/// The arrow in every refresh button, so all of them look the same. The Mac's own spinner takes its place while Wyskr works.
struct RefreshArrow: View {
    let isWorking: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // With Reduce Motion on, the arrow stays and is only grey, because its button is off.
        let showsSpinner = isWorking && !reduceMotion
        Image(systemName: "arrow.clockwise")
            .opacity(showsSpinner ? 0 : 1)
            // Over the arrow, so the button keeps its size. The button itself tells VoiceOver what's going on.
            .overlay { if showsSpinner { ProgressView().controlSize(.small).fixedSize().accessibilityHidden(true) } }
            .animation(.easeOut(duration: 0.2), value: showsSpinner)
    }
}
