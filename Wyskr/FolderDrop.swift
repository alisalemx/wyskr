import AppKit
import SwiftUI
import WyskrCore

extension View {
    /// Lets people drop folders anywhere on the window, which does the same as picking them with the **+** button.
    func addsDroppedFolders() -> some View { modifier(FolderDrop()) }
}

private struct FolderDrop: ViewModifier {
    @Environment(ProjectStore.self) private var store
    /// The folders held over the window right now.
    @State private var held: [URL] = []

    func body(content: Content) -> some View {
        content
            .overlay { DropCue(folders: held).ignoresSafeArea() }
            .overlay { DropArea(held: $held) { FolderChooser.add($0, to: store) }.ignoresSafeArea() }
    }
}

/// Shows that the window takes the folders over it, and names them.
struct DropCue: View {
    let folders: [URL]

    var body: some View {
        ZStack(alignment: .bottom) {
            if let first = folders.first {
                ConcentricRectangle(corners: .concentric(minimum: 12), isUniform: true)
                    .stroke(.tint, lineWidth: 3)
                    .padding(4.5)
                Label(folders.count == 1 ? "Add “\(first.lastPathComponent)”" : "Add \(folders.count) folders", systemImage: "plus")
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .foregroundStyle(.white)
                    // Filled and raised, because it can land on a server's output.
                    .background(.tint, in: .capsule)
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
                    .frame(maxWidth: 360)
                    .padding(24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.15), value: folders.isEmpty)
        .allowsHitTesting(false)
    }
}

/// Takes the drop. It's an AppKit view because SwiftUI only says what's in a drag after the drop, and the window
/// shouldn't look ready for a file it won't take.
private struct DropArea: NSViewRepresentable {
    @Binding var held: [URL]
    let add: ([URL]) -> Void

    func makeNSView(context: Context) -> DropView { DropView() }

    func updateNSView(_ view: DropView, context: Context) {
        view.hold = { held = $0 }
        view.add = add
    }
}

final class DropView: NSView {
    var hold: ([URL]) -> Void = { _ in }
    var add: ([URL]) -> Void = { _ in }
    private var folders: [URL] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    /// Clicks go to what's under it. A drag still finds it, because macOS looks for the types a view takes instead.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        // A question that's open comes first.
        folders = window?.attachedSheet == nil ? (urls ?? []).filter(ProjectStore.canAdd) : []
        hold(folders)
        return operation(for: sender)
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { operation(for: sender) }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) { letGo() }

    override func draggingEnded(_ sender: any NSDraggingInfo) { letGo() }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let dropped = folders
        letGo()
        guard !dropped.isEmpty else { return false }
        add(dropped)
        return true
    }

    private func letGo() {
        folders = []
        hold([])
    }

    /// Never a move, because the app the folder came from could then delete it.
    private func operation(for sender: any NSDraggingInfo) -> NSDragOperation {
        guard !folders.isEmpty else { return [] }
        return [.copy, .link, .generic].first(where: sender.draggingSourceOperationMask.contains) ?? []
    }
}
