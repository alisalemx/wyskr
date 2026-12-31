import AppKit
import SwiftUI
import WyskrCore

/// The last part of what a server printed. It opens at the end and follows new lines, and short output starts at the top.
struct ServerOutput: View {
    let run: ServerRun

    var body: some View {
        OutputText(text: run.output.isEmpty ? "No output yet" : run.output)
            // Another server's output opens at its own end.
            .id(ObjectIdentifier(run))
            .background(.quinary, in: .rect(cornerRadius: 10))
    }
}

/// AppKit's text view, because SwiftUI's `Text` takes over half a second to lay out a full output, and the window waits for it.
private struct OutputText: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> OutputScrollView { OutputScrollView() }

    func updateNSView(_ view: OutputScrollView, context: Context) { view.show(text) }

    /// Takes the room it's given, whatever the text is.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: OutputScrollView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

final class OutputScrollView: NSScrollView {
    // The older layout system knows the text's exact height, so the end is really the end.
    private let textView = NSTextView(usingTextLayoutManager: false)

    init() {
        super.init(frame: .zero)
        drawsBackground = false
        hasVerticalScroller = true
        automaticallyAdjustsContentInsets = false

        textView.isEditable = false
        textView.isRichText = false
        textView.drawsBackground = false
        textView.font = .monospacedSystemFont(ofSize: NSFont.preferredFont(forTextStyle: .callout).pointSize, weight: .regular)
        textView.textColor = .labelColor
        textView.textContainerInset = NSSize(width: 10, height: 10)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.autoresizingMask = .width
        documentView = textView
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Only made in code") }

    func show(_ text: String) {
        let old = textView.string
        guard text != old else { return }
        keepingTheEnd {
            if !old.isEmpty, text.hasPrefix(old), let storage = textView.textStorage {
                // Only the new part, so what the person selected stays selected.
                storage.append(NSAttributedString(string: String(text.dropFirst(old.count)), attributes: textView.typingAttributes))
            } else {
                textView.string = text
            }
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        keepingTheEnd { super.setFrameSize(newSize) }
    }

    /// Stays at the end through a change, unless the person scrolled up.
    private func keepingTheEnd(_ change: () -> Void) {
        // Without a height yet, nobody can have scrolled, so it opens at the end.
        let wasAtEnd = contentView.bounds.height <= 0 || contentView.bounds.maxY >= textView.frame.maxY - 1
        change()
        guard wasAtEnd, contentView.bounds.height > 0, let container = textView.textContainer else { return }
        textView.layoutManager?.ensureLayout(for: container)
        textView.sizeToFit()
        contentView.scroll(to: NSPoint(x: 0, y: max(textView.frame.maxY - contentView.bounds.height, 0)))
        reflectScrolledClipView(contentView)
    }
}
