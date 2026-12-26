---
name: verify
description: Check that a change to Wyskr really works by using it the way a person would, and fix what it broke. Run it without asking after a change to how anything here behaves, before telling Ali it works, and before a commit when that hasn't been done. Also run it when Ali asks to verify, test, or try something. Not for a change that can't affect behaviour, like docs or a comment, or for whether an animation feels right.
argument-hint: "[what to check, like a change, a feature, or everything]"
---

# Verify Wyskr

Show that the change works by using the real thing the way a person would. Passing tests and a clean build are part of that, and never enough alone. How you check is up to you, and what earlier sessions learned about this project is below.

- **Match the effort to the change.** This runs before every commit that changes how something behaves, so stop at once when nothing could have broken or it's already verified. Check a risky change or a release from start to finish, along with the ways it could go wrong.
- **Keep it safe.** Use a local copy, a staging address, or test data. Never send, buy, publish, deploy, or change live data to test something, and never enter Ali's passwords. Follow Ali's rule on costs before a check that calls a paid service many times.
- **Fix what this change broke.** Tell Ali about anything that was broken before, and leave it alone. When Ali asked for the check by name, show what failed before fixing it.
- **Leave looks and words to their reviews.** Verify first, then run `review-design` or `review-writing` when the session has them. If it doesn't, tell Ali those reviews are still to do.
- **Be straight about the result.** Say something works only when you saw it work, and say what you couldn't check.

## Keep this skill current

**Last checked:** 2026-12-26.

Update what's below in the same change that makes it wrong. When the date is over a month old, compare it with the project before relying on it. Save what the next session would otherwise have to work out again, only after seeing it work, and keep private details, passwords, and keys out.

## What we know about checking this project

Run the tests with `swift test --package-path WyskrCore`. They cover the list of projects, reading Git status, checking GitHub, finding running servers, and starting and stopping them, use throwaway folders, repos, and settings, and never open the app. The Git ones need `sandbox-exec`, which fails inside another sandbox. The server ones start small `nc` and Node servers on this Mac only and stop them again, so they need Node.

**Ask Ali before opening the app or its menus, panel, or dialogs.** They can take over the keyboard and mouse even when the app stays in the background, so Ali can't use the Mac. Until Ali says it's a good time, check with the build and the tests, and list what still needs the screen.

Build and open it as "Run it" in [AGENTS.md](../../../AGENTS.md) says, and keep the `-g` so it opens behind what Ali is doing.

1. **Find your copy.** Run `pgrep -f "$PWD/build/Build/Products/Debug/Wyskr.app"` from the folder you built in. The full path matters, because another worktree may have its own copy open.
2. **Look at it.** `swift .agents/skills/verify/look.swift <process ID>` opens the menu bar panel and prints the number of the window and the panel. Capture each one with `screencapture -x -o -l<number> <file>`, saved outside the repo, and look at the picture.
3. **Close it** with `kill <process ID>`.

What should happen:

- The window opens at 900 by 620 points. With no projects it says "No projects yet" and has **Add projects…**.
- The menu bar has Wyskr's own cat. It's an outline with closed eyes when nothing is running, and turns solid with open eyes within about three seconds of a server starting in a listed project. Its panel is 360 points wide and has a title row with a **+** button, then the projects, then **Open Wyskr**, **Settings…**, and **Quit**. **Open Wyskr** brings the window forward and closes the panel, and **+** closes it before the folder dialog opens.
- The window and the panel group the same projects under Closed by itself, Running, and Not running, and leave out a heading that has none. "Not running" folds away in the panel and stays that way the next time it opens.
- Starting a server moves its project to Running. Inside a project, each server keeps its place when it starts or stops.
- A running server has a filled round button and its address, like `localhost:5173`, which goes away within about three seconds of the server stopping.
- An open Claude Code session, or another coding agent, isn't in the list and doesn't wake the cat. A server it starts is, and does.
- The first start of each server shows its command and asks. Changing the script makes it ask again.
- A project with no `dev` or `start` script says "No servers" in the window, with **Set start command…**, which is also in its Control-click menu in the list. It opens a sheet with the project's scripts, or only a field when there are none. Saving starts nothing, gives the project a start button in the window and the panel, and turns the button into **Change start command…**, which can also remove it. The first start still shows the command and asks.
- In the window, a running server that Wyskr started has a button for its output, which shows under the servers. The panel doesn't have that button, also while a server is starting. Stopping a server from outside Wyskr shows its program and folder and asks first.
- A server started with `npm run dev:api` in a terminal shows once, as `dev:api`. If `dev` starts two servers, there's one `dev` row with two addresses, and stopping it closes both. One started without a script goes by its program, like `node`. The scripts that aren't running fold into **Start…** when there are several or a server has no known script.
- A server that closes by itself says "Closed, see why", which opens its output, in the list's place in the panel and under the servers in the window. Its red mark turns white on a selected row filled with the accent colour. **Done** in the panel and **Clear output** in the window clear it.
- A Git project has a mark at the right edge, in the panel and the window's list, as "Sync marks" in [DESIGN.md](../../../docs/DESIGN.md) describes. In the panel, its branch is beside its name, with its number of changes, what there is to push or pull, and when it was last fetched under it. When a long name and a long branch don't fit, both are shortened in the middle and can still be told apart, and hovering shows the path, the branch, and the whole status. To act out an old fetch, change the date of a throwaway repo's `.git/FETCH_HEAD` with `touch -t`. In the window's list, every project has its name with that same status line under it, and all the rows are the same height. Any other folder says "Not a Git project". A change in a project shows up within about five seconds.
- **+**, in the window and the panel, opens the folder dialog right away, and it takes several folders. A folder with Git projects in it adds them all and says how many. A project adds itself without a message. An empty folder says "No projects found" and offers **Add as project**. A project with other Git projects inside offers those too.
- Dropping folders on the window or the Dock icon does the same as picking them with **+**. While they're over the window, it has an accent outline and a label with the folder's name or the number of folders. A file alone gets no outline and isn't taken, and one dropped along with folders is left out. A drop on the Dock icon opens the window when it was closed. The panel takes no drops.
- A project added by itself has **Remove from Wyskr** when you Control-click it, and one found in a watched folder names that folder and offers to remove it. **Settings…** lists every watched folder with **Remove…**, which asks first.
- Opening the panel or window for the first time usually fills in within about a third of a second, with the project names there from the start. Anything slower shows grey placeholders, then words like "Reading Git…" after about five seconds. The rows keep their height throughout, and the placeholders don't come back on a later refresh. A refresh that takes over a second shows the same circling line as a GitHub check, with "Reading Git…". The window opens on a project with a running server, without showing another one first.
- A new Git project in a watched folder shows up within about five seconds.
- With a watched folder that has no Git projects in it, the list says "No Git projects found" and names the folder.
- **Settings…**, in the panel and the app's menu, opens a window with **Show Wyskr in**, **Open at login**, and **Check GitHub for new commits**, which starts off. Changing the place adds or removes the Dock icon and the cat straight away, keeps the Settings window open, and leaves servers running. With only the menu bar, the window has a gear button with **About Wyskr**, **Settings…**, and **Quit**.
- With the GitHub check on, a project on GitHub says "checked" and when, within about ten seconds of the panel or window opening. While it asks, usually 2 to 3 seconds, a grey line circles the mark of each project it asks about, and the panel's title row and the open project's details say "Checking GitHub…". Nothing else moves. It asks again only after five minutes, so opening the panel sooner shows nothing. One whose branch is behind GitHub says "New commits to pull". No file in the project changes. Turning it off goes back to the last fetch within about five seconds.
- **About Wyskr**, in the app's menu and that gear button, opens one small window with the version and the Fluffy Pixel logo, which changes colour in dark mode. Asking again doesn't open a second one, it never opens by itself, and its two links open in the browser.
- Closing every window leaves Wyskr running, also with only the Dock, and clicking its Dock icon or opening it again brings the window back.
- Opened at login, Wyskr shows no window.
- The app in front is still the one Ali was using.

Good to know:

- Every copy of Wyskr on the Mac shares one saved list, including Ali's. Run `defaults read ca.fluffypixel.wyskr` first, and put back anything your check changes.
- To see the list with projects in it, open your copy with `--args -projects '("<full path>")' -parentFolders '("<full path>")'`. It shows those folders without saving them, as long as you don't add or remove anything in the app. It does save the projects it found under `foundProjects`, which is harmless, because Wyskr ignores any that aren't in a saved parent folder and the next search replaces them.
- To check adding and removing for real, use the window's **+** button. The folder dialog only takes keys while Wyskr is in front. Command-Shift-G goes to a folder, and it opens in the last one used.
- `docs/pictures/draw.sh <folder>` draws the window and the panel in light and dark with made-up projects, without opening the app. Look at them after a change to either. `Pictures.swift` there also shows how to get the window's list, its toolbar, and an active title bar to draw, which `cacheDisplay` alone doesn't. The panel's see-through background and the glass behind the list come out plain.
- To look at another screen without opening the app, compile the views with `WyskrCore` into a small program outside the repo, put them in an `NSWindow` that's never shown, and save it with `cacheDisplay`. Set its activation policy to prohibited and give it its own `UserDefaults(suiteName:)`, with a name no other session would pick, because a throwaway home folder doesn't separate those and a shared name loads another session's projects. Check that every project is one you made before starting a server, and call `stopAll()` before it exits. Put it in a small `.app` with the build's `Assets.car` and `NSAccentColorName` in its `Info.plist` to get the icons and the accent colour, and set `CFFIXED_USER_HOME` to a throwaway folder so it can't touch the real settings. It doesn't show the real panel's background, and the window's sidebar comes out empty unless you draw `Sidebar` by itself. To see a selected row in the accent colour, set `isEmphasized` on its `NSTableRowView`. Without that it comes out black. To check that the rows are even, print the height of every `NSTableRowView`.
- To draw the message after adding, call `layout()` on `FolderChooser.alert(for:)` and save its window's content view. Set its `icon` from the build's `AppIcon.icns`, because the small program has no icon of its own.
- To press a button in that small program, set `AXEnhancedUserInterface` to true on its own `NSApp`, walk `accessibilityChildren` from the window's content view, and call `accessibilityPerformPress` on the one with the right label. Mouse events don't reach a window that's never shown.
- To act out a GitHub check without going online, build that small program in Debug with `@testable import WyskrCore` and pass `GitMonitor(settings:askGitHub:)` an answer that waits. Give throwaway repos a `https://github.com/example/…` remote, which Wyskr only reads. To act out Reduce Motion, set `\._accessibilityReduceMotion` in the environment.
- Views in a window that was never shown don't react to changes, so a list stays as it was first drawn. To check something that changes, like loading, give the window an alpha of 0, place it far off screen, and call `orderBack`. That's also how `MainWindow` runs in an `NSHostingController`.
- To hold a loading state still, draw `PanelList` or `Sidebar` with `loadingPhase` set in the environment and a `ServerMonitor` made with another, empty `ProjectStore`. To act out a Git that never answers, replace a throwaway repo's `.git/config` with a named pipe. Wyskr gives up after 30 seconds.
- To run the real app without showing it, build a copy outside the repo with its own bundle ID, `INFOPLIST_KEY_LSUIElement: YES`, and `MenuBarExtra` never inserted. At the start of `WyskrApp.init`, swizzle `NSWindow` so every window has an alpha of 0, and `NSApplication` so it can't activate or change its activation policy. Open it with `NSWorkspace` and `activates = false`. It then shows whether windows open, close, and come back, and `cacheDisplay` on a window's frame view draws it with its title bar.
- In that copy, run a menu item with `performActionForItem(at:)` on its `NSMenu`. The window's toolbar menus are in each toolbar item's `menuFormRepresentation`.
- To act out a drop on the Dock icon, run `open -g -a <that copy> <folder>…`, which sends the same event. Afterwards take the copy off macOS's list of apps with `lsregister -u`, because it says it opens folders. To act out a drag over a window, pass `DropView` an `NSDraggingInfo` of your own with a pasteboard from `NSPasteboard.withUniqueName()`, so the Mac's real drag pasteboard is left alone. `_hitTest:dragTypes:` on the window's frame view says which view macOS would give the drag to.
- To act out a login, set `appleEvent` on that `NSWorkspace.OpenConfiguration` to an open event whose `keyAEPropData` is `keyAELaunchedAsLogInItem`.
- The tests never contact GitHub. To check the real thing, clone a public repo to a throwaway folder and use `GitMonitor(settings:)` from a small program outside the repo, with its own `UserDefaults(suiteName:)`. Leave its home folder alone, because `gh` finds its sign-in there. To act out new commits, clone with `--depth 6`, then move `refs/remotes/origin/main` and the branch back one commit. Don't turn the setting on in Ali's own copy.
- `-place menuBarAndDock`, `menuBar`, or `dock` opens a copy with that choice without saving it. Don't turn on **Open at login** in a test copy, because it adds that copy to Ali's login items.
- An Accessibility press on **Open Wyskr** doesn't bring the app forward, because macOS only allows that after a real click. Post a mouse click to test it.
- Scroll a project into view before opening its menu through Accessibility, or the menu doesn't open.
- To see dark mode, note the Mac's own setting first, switch it to dark, and switch it back when you're done.
- The cat takes its colour from the desktop picture behind the menu bar, so it stays black in dark mode over a light picture.
- The menu bar icon isn't in the app's own list of windows, even when it's showing. `look.swift` finds it through Accessibility, so the app running the check needs that permission.
- `look.swift` sometimes reports no icon, then finds it a minute later with nothing changed. A crowded menu bar on a MacBook with a notch is the likely cause, because macOS hides icons that don't fit. Try again before calling it a bug.
- Text in a capture looks pale because the window is in the background.
- Not checked yet: a Mac running macOS 26, the white cat over a dark desktop picture, and, since the panel and window were redesigned, anything that needs the real app on screen: **Open Wyskr**, **Settings…** in the panel, turning the GitHub check on and off, switching places while Settings is open, dragging the cat out of the menu bar, a real login, the panel's material and how it changes height, the panel closing before the folder dialog opens, the message after adding, a real drag from Finder to the window or the Dock icon, removing a folder in Settings, the sheets, hovering, what VoiceOver reads while something loads or is checked, how the circling line feels over the panel's real background, picking a script from **Start…**, and picking or typing a start command.
- Test Git features on a throwaway repo, never on one of Ali's projects. Compare every file in its `.git` folder before and after, because Wyskr must not change any.
- Test starting and stopping on a small server you started yourself. Have it listen on `127.0.0.1`, because one open to the whole network can bring up a macOS firewall question on Ali's screen.
- npm replaces its own arguments with a line like `npm run dev`, and leaves out `-w web` and `--prefix web`, so that line alone doesn't say which folder's script is running.
- One `wrangler dev` opens several ports across several programs, and Wyskr should show only its main one, 8787 by default. Vite and Astro open one each.
- To check real tools without an app window, a small Swift program that uses `WyskrCore` can start and stop Vite and Wrangler in copies outside the repo. Give it its own `UserDefaults(suiteName:)`, so it can't approve commands in the real settings.
- `defaults read ca.fluffypixel.wyskr approvedCommands` holds the approved commands, and `startCommands` the ones people set, both shared by every copy like the projects are.
- Clicking an address opens a tab in Ali's browser, so say so afterwards.
