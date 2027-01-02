import AppKit
import SwiftUI
import WyskrCore

/// The last part of what a server printed. It opens at the end and follows new lines, and short output starts at the top.
struct ServerOutput: View {
    let run: ServerRun

    var body: some View {
        OutputText(run: run)
            // Another server's output opens at its own end.
            .id(ObjectIdentifier(run))
            .background(.quinary, in: .rect(cornerRadius: 10))
    }
}

/// AppKit's text view, because SwiftUI's `Text` takes over half a second to lay out a full output, and the window waits for it.
/// It follows the output by itself. Through SwiftUI, every new line would lay out the whole project again, which is a lot
/// of work for a busy server, and macOS keeps a little memory each time.
private struct OutputText: NSViewRepresentable {
    let run: ServerRun

    func makeNSView(context: Context) -> OutputScrollView {
        let view = OutputScrollView()
        view.show(Self.text(of: run))
        context.coordinator.following = Task { [weak view, run] in
            for await text in Observations({ Self.text(of: run) }) {
                guard let view else { return }
                view.show(text)
            }
        }
        return view
    }

    func updateNSView(_ view: OutputScrollView, context: Context) {}

    static func dismantleNSView(_ view: OutputScrollView, coordinator: Coordinator) { coordinator.following?.cancel() }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var following: Task<Void, Never>?
    }

    private static func text(of run: ServerRun) -> String {
        if run.isFromBefore {
            return "This server kept running while Wyskr was closed, so its output can’t be shown. To see new output, stop the server and start it again."
        }
        return run.output.isEmpty ? "No output yet" : run.output
    }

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
            if let dropped = Self.dropped(from: old, in: text), let storage = textView.textStorage {
                // Only what changed, so what the person selected stays selected, and the rest isn't laid out again.
                let kept = old.utf16.count - dropped
                let new = (text as NSString).substring(from: kept)
                // Two edits, because AppKit would treat them together as a change to everything between them.
                storage.append(NSAttributedString(string: new, attributes: textView.typingAttributes))
                storage.deleteCharacters(in: NSRange(location: 0, length: dropped))
            } else {
                textView.string = text
            }
        }
    }

    /// How much of the old text's start is gone when the new text goes on from the rest. A full output loses its oldest part
    /// with every new line. Nothing when the new text is a different one.
    static func dropped(from old: String, in new: String) -> Int? {
        guard !old.isEmpty else { return nil }
        if new.hasPrefix(old) { return 0 }
        let old = old as NSString, new = new as NSString
        // Long enough to be in the old text only once, in most cases.
        let start = new.substring(to: min(200, new.length))
        var place = old.range(of: start, options: .literal)
        // Repeated lines can match in more than one place, and only the right one goes on to the end.
        for _ in 0..<20 where place.location != NSNotFound {
            let rest = old.length - place.location
            if rest <= new.length, old.substring(from: place.location) == new.substring(to: rest) { return place.location }
            let next = place.location + 1
            place = old.range(of: start, options: .literal, range: NSRange(location: next, length: old.length - next))
        }
        return nil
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
