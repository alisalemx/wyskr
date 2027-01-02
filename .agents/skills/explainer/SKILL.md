---
name: explainer
description: Explain Wyskr, a system inside it, or a change to it at a high level, as an interactive page, a short video, or both, that Ali can ask follow-up questions about, like pairing with someone at a whiteboard. Use it when Ali asks for an explainer, asks to be walked through how something here works, or wants a pull request or a technical design explained to coworkers. After building something complex for Ali, offer one in a line and make it only on a yes. Not for a quick question that a few sentences answer, or for filming a site or a feature, which is product-clip.
argument-hint: "[what to explain, plus who it's for and whether it's a page, a video, or both]"
---

# Explain Wyskr

Give someone a working picture of the system without reading its code, in about five minutes: what the main parts are, how they work together, which decisions shaped it, and what they cost. It's mostly for things Ali doesn't know yet, so assume no knowledge of the system. Choose the shape, the visuals, and the interactions that explain this system best.

## Ali's choices

- **Ask Ali every time whether to make a page, a video, or both,** with a multiple-choice question, before you start reading. Skip it only when the request names the format. A page is for exploring, a video gives the big picture first, and a video takes longer and uses more of Ali's limit.
- **It's for Ali unless Ali says otherwise.** Ali is a designer who doesn't read code. For engineers, add the real names of files and services.
- **Use the project's own look.** When it has none, pick a simple one yourself and skip looking for a design direction, because Ali is there to learn and not to choose a style.
- **One for Ali alone gets your own check.** Run `review-design` and `review-writing` on one that's going to other people. If the session doesn't have them, tell Ali they're still to do.

## What has to be true

- **Every claim comes from the code, the project's notes, or Ali.** Follow at least one real action through the code from start to finish. When the docs disagree with the code, go with the code and tell Ali. When nothing records why something was decided, say that the reason is your reading.
- **It works for whoever opens it,** on a phone and a computer, in light and dark, with a keyboard, and with motion turned off.
- **It says which version it describes,** with the commit and the date.
- **Nothing private is in it:** no keys, passwords, or details about people. A page is published as a Claude artifact when the session can do that, so when the code isn't Ali's own, ask first. On a no, or in an agent without artifacts, like Codex or Antigravity, make it one local HTML file and open it for Ali.

Follow Ali's own design and writing instructions when the session has them, and the artifact tools' own guide for a page that will be one. For a video, load `remotion-best-practices`, build it in the scratchpad, and make it work with the sound off, in 60 to 90 seconds.

## Afterwards

Show it to Ali with the tradeoff or weak spot most worth asking about, then answer questions in plain words, going back to the code when you aren't sure. Add an answer to the page when the next reader would want it too. When a question turns up a real problem, tell Ali and leave the code alone until Ali says to fix it. An artifact starts private, so Ali has to share it from its Share menu before a link works for anyone else.

## Keep this skill current

**Last checked:** 2026-12-25.

Update what's below in the same change that makes it wrong. When the date is over a month old, compare it with the project before relying on it.

## What we know about explaining this project

- **Start with** [PRODUCT.md](../../../docs/PRODUCT.md) for what it does, then `Wyskr/WyskrApp.swift`, which sets up the window and the menu bar panel.
- **The main parts** are the window (`MainWindow.swift`) and the panel (`MenuBarPanel.swift`). Both show the projects from `ProjectStore` in `WyskrCore/`, in the groups that `ProjectArrangement` puts them in, by what's running, by Git status, or by watched folder, with the headings and the pin button from `ProjectGroups.swift`, which also keeps projects in place under the pointer, with the same `ServerRow.swift` for each server. `Browsers.swift` finds the Mac's browsers and opens a server's address in the picked one. `ProjectSelection` keeps which projects are selected in the window, `SelectionActions.swift` has what works on several, and `ServersToStop` stops their servers together. `AddButton.swift` and `FolderChooser.swift` add projects, `FolderDrop.swift` takes folders dropped on the window, `AppDelegate` in `WyskrApp.swift` takes the ones dropped on the Dock icon, `FolderSearch` works out what a picked folder is and finds the projects in it, and `AddResult` says what was found. `GitMonitor` reads each project's Git status through `Git`, which can only read, and `ProjectWatcher` tells it which projects had a file change, so it only reads those. When the setting is on, it also asks `GitHub` for each branch's latest commit, through the GitHub CLI. `UpdateMonitor` asks `GitHub` for Wyskr's own latest version when that setting is on or the person chooses **Check for updates…**, and `UpdateButton.swift` links to it and says what a check found. `SyncMark` decides whether a project is synced, and `SyncMarks.swift` draws its marks. `ServerMonitor` finds the running servers, and looks every two seconds. `RunningScript` works out which script started one from outside Wyskr. `StartCommand` finds the servers a project can start, `FoundCommands` remembers them until a folder or package.json they came from changes, `ServerRunner` starts and stops them, and lets them go on without Wyskr when it quits, `CrashAlerts.swift` sends a notification when it says that one crashed, and `Questions.swift` shows what the person has to answer first. `Skeleton.swift` draws the placeholders while something is read for the first time. `GitMonitor` also says which projects it's busy with, and `SyncMarks.swift` draws the line around their marks. `SettingsView.swift` is the Settings window, with `PanelShortcutSetting.swift` for the keys that open the panel. `ShortcutListener` hears those keys, and `RightClickMenu.swift` opens the panel for them. `AppSettings` keeps where Wyskr shows, the panel's shortcut, how projects are grouped, which browser opens addresses, whether quitting stops servers, whether it notifies about crashes, and what it checks on GitHub. `AboutView.swift` is the About window.
- **An action worth following:** starting a server, from `StartButton` in `ServerRow.swift` to `ServerRunner.start`, which asks first, and `ServerRun`, which runs the command and keeps its output.
- **Its look** is in [DESIGN.md](../../../docs/DESIGN.md).

## Explainers made so far

None yet.
