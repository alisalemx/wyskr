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

**Last checked:** 2026-12-25.

Update what's below in the same change that makes it wrong. When the date is over a month old, compare it with the project before relying on it. Save what the next session would otherwise have to work out again, only after seeing it work, and keep private details, passwords, and keys out.

## What we know about checking this project

Run the tests with `swift test --package-path WyskrCore`. They cover the list of projects, reading Git status, and finding running servers, use throwaway folders, repos, and settings, and never open the app. The Git ones need `sandbox-exec`, which fails inside another sandbox. The server ones start small `nc` and Node servers on this Mac only and stop them again, so they need Node.

**Ask Ali before opening the app or its menus, panel, or dialogs.** They can take over the keyboard and mouse even when the app stays in the background, so Ali can't use the Mac. Until Ali says it's a good time, check with the build and the tests, and list what still needs the screen.

Build and open it as "Run it" in [AGENTS.md](../../../AGENTS.md) says, and keep the `-g` so it opens behind what Ali is doing.

1. **Find your copy.** Run `pgrep -f "$PWD/build/Build/Products/Debug/Wyskr.app"` from the folder you built in. The full path matters, because another worktree may have its own copy open.
2. **Look at it.** `swift .agents/skills/verify/look.swift <process ID>` opens the menu bar panel and prints the number of the window and the panel. Capture each one with `screencapture -x -o -l<number> <file>`, saved outside the repo, and look at the picture.
3. **Close it** with `kill <process ID>`.

What should happen:

- The window titled "Wyskr" opens, 720 by 480 points, and says "No projects yet".
- The menu bar has Wyskr's own cat. It's an outline with closed eyes when nothing is running, and turns solid with open eyes within about three seconds of a server starting in a listed project. Its panel is 320 points wide, says "No projects yet" too, and has **Open Wyskr** and **Quit**. **Open Wyskr** brings the window forward and closes the panel.
- With projects saved, the window and the panel list the same ones in the same order, each with its name and folder path.
- Under a project, each running server has a line with its address, like `localhost:5173`, which goes away within about three seconds of the server stopping. Each server the project can start has a line with a start button, and keeps its place in the list when it starts or stops.
- The first start of each server shows its command and asks. Changing the script makes it ask again.
- A server Wyskr started has buttons for its output and to stop it. Stopping one from outside Wyskr shows its program and folder and asks first.
- A server that closes by itself says "Closed, see why", which opens its output.
- Under the path, a Git project shows its branch and number of changes, then how it compares with its remote branch and when it was last fetched. Any other folder says "Not a Git project". A change in a project shows up within about five seconds.
- The window's **+** menu has **Add Project…** and **Add Parent Folder…**, then a way to remove each parent folder. A project added by itself has **Remove from Wyskr** when you Control-click it.
- A new Git project in a parent folder shows up within about five seconds.
- With a parent folder that has no Git projects in it, the list says "No Git projects found" and names the folder.
- The app in front is still the one Ali was using.

Good to know:

- Every copy of Wyskr on the Mac shares one saved list, including Ali's. Run `defaults read ca.fluffypixel.wyskr` first, and put back anything your check changes.
- To see the list with projects in it, open your copy with `--args -projects '("<full path>")' -parentFolders '("<full path>")'`. It shows those folders without saving them, as long as you don't add or remove anything in the app.
- To check adding and removing for real, use the window's **+** menu. The folder dialog only takes keys while Wyskr is in front. Command-Shift-G goes to a folder, and it opens in the last one used.
- To look at a screen without opening the app, compile the views with `WyskrCore` into a small program outside the repo, put them in an `NSWindow` that's never shown, and save it with `cacheDisplay`. Set its activation policy to prohibited and give it its own `UserDefaults(suiteName:)`. It shows layout and colour, but not the real panel's background or the asset catalog's accent colour.
- An Accessibility press on **Open Wyskr** doesn't bring the app forward, because macOS only allows that after a real click. Post a mouse click to test it.
- Scroll a project into view before opening its menu through Accessibility, or the menu doesn't open.
- To see dark mode, note the Mac's own setting first, switch it to dark, and switch it back when you're done.
- The cat takes its colour from the desktop picture behind the menu bar, so it stays black in dark mode over a light picture.
- The menu bar icon isn't in the app's own list of windows, even when it's showing. `look.swift` finds it through Accessibility, so the app running the check needs that permission.
- `look.swift` sometimes reports no icon, then finds it a minute later with nothing changed. A crowded menu bar on a MacBook with a notch is the likely cause, because macOS hides icons that don't fit. Try again before calling it a bug.
- Text in a capture looks pale because the window is in the background.
- Not checked yet: a Mac running macOS 26, the white cat over a dark desktop picture, and whether **Open Wyskr** closes the panel.
- Test Git features on a throwaway repo, never on one of Ali's projects. Compare every file in its `.git` folder before and after, because Wyskr must not change any.
- Test starting and stopping on a small server you started yourself. Have it listen on `127.0.0.1`, because one open to the whole network can bring up a macOS firewall question on Ali's screen.
- One `wrangler dev` opens several ports across several programs, and Wyskr should show only its main one, 8787 by default. Vite and Astro open one each.
- To check real tools without an app window, a small Swift program that uses `WyskrCore` can start and stop Vite and Wrangler in copies outside the repo. Give it its own `UserDefaults(suiteName:)`, so it can't approve commands in the real settings.
- `defaults read ca.fluffypixel.wyskr approvedCommands` holds the approved commands, shared by every copy like the projects are.
- Clicking an address opens a tab in Ali's browser, so say so afterwards.
