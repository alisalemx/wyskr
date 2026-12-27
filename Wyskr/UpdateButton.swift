import AppKit
import SwiftUI
import WyskrCore

/// Opens the page of the newer version in the browser. There's no button when there's nothing newer.
struct UpdateButton: View {
    var closePanel: DismissAction?

    @Environment(UpdateMonitor.self) private var updates
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let version = updates.newVersion {
            Button("Get Wyskr \(version.description)") {
                closePanel?()
                openURL(version.page)
            }
            .help("Opens \(version.page.absoluteString)")
        }
    }
}

/// Asks GitHub for the latest version right away and says what it found, also when the check in Settings is off.
struct CheckForUpdatesButton: View {
    @Environment(UpdateMonitor.self) private var updates
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(updates.isCheckingNow ? "Checking for updates…" : "Check for updates…") {
            // Now and not with the answer, so Wyskr doesn't come forward once the person has gone on to something else.
            NSApp.activate()
            guard !UpdateAlert.bringForward() else { return }
            Task {
                guard let answer = await updates.checkNow() else { return }
                UpdateAlert.show(answer, current: updates.current) { openURL($0) }
            }
        }
        .disabled(updates.isCheckingNow)
    }
}

/// What Wyskr says after the person asked for a check.
@MainActor
enum UpdateAlert {
    private static var open: NSAlert?

    /// False when none is open.
    static func bringForward() -> Bool {
        open?.window.makeKeyAndOrderFront(nil)
        return open != nil
    }

    static func show(_ answer: UpdateAnswer, current: AppVersion?, openPage: @escaping @MainActor (URL) -> Void) {
        // Outside the task, because an open alert would hold up everything else on the main thread, like reading a server's output.
        RunLoop.main.perform {
            MainActor.assumeIsolated {
                guard !bringForward() else { return }
                let alert = alert(for: answer, current: current)
                open = alert
                defer { open = nil }
                if alert.runModal() == .alertFirstButtonReturn, case .newer(let version) = answer { openPage(version.page) }
            }
        }
    }

    static func alert(for answer: UpdateAnswer, current: AppVersion?) -> NSAlert {
        let alert = NSAlert()
        let have = current.map { "You have \($0)." } ?? ""
        switch answer {
        case .newer(let version):
            alert.messageText = "Wyskr \(version) is out"
            alert.informativeText = have
            alert.addButton(withTitle: "Get Wyskr \(version)")
            // Escape presses it too.
            alert.addButton(withTitle: "Not now").keyEquivalent = "\u{1b}"
        case .upToDate:
            alert.messageText = "You have the latest version"
            alert.informativeText = current.map { "Wyskr \($0)" } ?? ""
            alert.addButton(withTitle: "Done")
        case .noAnswer:
            alert.messageText = "No answer from GitHub"
            alert.informativeText = "Wyskr couldn’t check for updates. Check your connection and try again."
            alert.addButton(withTitle: "Done")
        }
        return alert
    }
}
