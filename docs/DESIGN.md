# Wyskr design

Wyskr looks native to the Mac and feels calm. It uses Apple's own controls and typeface, with a light brand on top: an app icon, a menu bar icon, one accent colour, and a short guide to how it sounds.

## Colour

The accent colour is teal, inspired by the app icon’s background: `#0B7A7C` in light mode and `#138284` in dark, both with white text on them. It stays apart from the green, yellow, and red that show status, and those three are only for what they normally mean: green is fine, yellow is a warning, and red is something that went wrong. Everyday work is grey. macOS uses the teal when a person's accent colour is set to Multicolour, and their own choice wins otherwise. Everything else is a system colour, except the teal for links.

Links, like a server's address, are a teal made for small text: `#096C6E` in light mode, a little darker than the accent, and `#45BDBF` in dark, much lighter. The accent has to be dark enough for white text on it, which makes it too dark to read as text itself in dark mode. Links stay teal when a person picks their own accent colour, because some of those, like yellow, are hard to read as text. (December 26, 2026)

## Typography

The system typeface and Apple's text styles.

## Layout and components

Both group projects the same way, which Settings offers three choices for. By **What's running**, the default, the order is **Closed by itself**, because that needs attention first, then **Running**, then **Pinned**, then **Not running**. Starting a server moves its project up to Running, and inside a project every server keeps its place, except the ones that fold into **Start…**.

- **Grouping by Git status:** the headings are **Closed by itself**, **Pinned**, **Uncommitted changes**, **Commits to push or pull**, **No remote branch**, **Can't tell if synced**, **Synced**, and **Not a Git project**, without the ones that have no projects. What there is to do comes first. (December 26, 2026)
  - A project's first sync mark decides its heading, so one with changes and commits to push is under Uncommitted changes.
  - A closed server still goes to the top, because it needs attention first, and pinned projects are next, because a pin means "near the top" in every grouping.
  - Running projects come first under their heading. In the panel they show their servers as always, and in the window's list they say "Running" beside the name, with a dot in the accent colour, because no heading says it there. When one of a project's servers closed, "Closed" takes that place.
  - In the panel, the headings with nothing to do fold away like "Not running", and Wyskr remembers each one. A project that's running stays when its heading folds, so its servers can still be stopped, and the heading says how many are hidden.
  - Projects keep their places while the pointer is over the list, and only their marks and words change, because a GitHub check or a saved file could otherwise move a row away from a click. They move when the pointer leaves. Pinning is the exception, because the person asked for that move.
  - Everything waits under one heading until every project was read once, so projects don't move from heading to heading while Wyskr loads.
- **Grouping by folder:** a heading for each watched folder with projects in it, in alphabetical order, then **Not in a watched folder** for the ones that were added by themselves. **Closed by itself** and **Pinned** stay above them, for the same reasons as by Git status. (December 27, 2026)
  - The heading is the folder's name, because a whole path rarely fits. When two watched folders share a name, both show their path instead. The tooltip always has the path.
  - Running projects come first in their folder and say "Running" in the window's list, and projects keep their places while the pointer is over the list, like by Git status.
  - In the panel every folder folds away, open or closed as it was left, because someone may only care about one of them for now. A project that's running stays in sight. The heading of a folded one says how many are hidden and how many of those aren't synced, like "2 hidden · 1 not synced".
  - In the panel no line divides the projects inside a folder, because it would look like the start of another one.
- **Menu bar panel:** for a quick look and for starting or stopping a server. It follows the Mac's own Wi-Fi menu: the system's material behind it, a bold title row, grey section headings, dividers between sections, round icons, and plain menu items at the end.
  - A project that's closed or running shows its Git status and every server it has. The others take one row each, and one with several servers opens to show them.
  - "Not running" folds away and the pinned projects stay, like "Other Networks", and Wyskr remembers it.
  - The panel is 360 points wide and as tall as its list, up to about 600 points before the list scrolls.
  - The branch is beside the project's name. When they don't both fit, a short one stays whole and the long one is shortened. Two long ones share the line, with a little more for the name. (December 26, 2026)
  - While "Not running" is folded, its heading says how many of its projects aren't synced.
- **Right-click menu:** a right-click or Control-click on the menu bar icon opens a Mac menu with the items at the end of the panel, **Open Wyskr**, **Settings…**, and **Quit**, and with **Check for updates…**. It opens under the icon, and an open panel closes first, so the two never overlap. (December 27, 2026)
- **Panel shortcut:** keys that open the panel from any app and close it again. There are none until someone sets them in Settings, because any choice could clash with another app's. (December 27, 2026)
  - Settings shows the keys on a button that changes them, with a small **×** beside it that removes them. While it waits for new keys, it says "Press keys…" in an accent outline, like a field that's ready for typing, and Escape or **Cancel** keeps the old ones.
  - It takes two of ⌃, ⌥, and ⌘ with another key, or a function key. With only one of them, it would take keys like ⌘C or ⌃C away from every other app.
  - The line under it says why some keys were turned down, like "macOS already uses ⌃⌘Q", and it's darker then, so nobody misses it.
  - It's off when Wyskr is only in the Dock, because there's no panel then, and the keys stay saved.
- **Window:** a list of projects beside one project's Git status, servers, and output. Every project in the list has two lines, its name and its status, so the rows are the same height and the list is easy to scan. A long name is shortened in the middle, here and in the panel, because the end often tells two apart. The project's details show it in full. The output fills the room that's left, and everything scrolls when there isn't enough.
- **Several projects selected:** the window's list takes Command, Shift, the arrow keys, and Command-A the way Finder does, and the menu bar panel stays a quick look with no selection. (December 26, 2026)
  - The right side keeps showing the project that was open. When that one leaves the selection, it shows the first selected one in the list, and stays on it.
  - What works on several is only in the Control-click menu, which also opens with Control-Return and with VoiceOver.
  - Every action says how many it's about, like "Pin 2 projects", because some may be pinned already. Removing a watched folder says how many projects leave with it, because that can be more than the selected ones.
  - Escape goes back to the project on the right. One always stays selected, because the window always shows something.
  - A project that a search hides is left out until the search ends, so nothing happens to one that's out of sight.
  - Removing several asks first, though removing one doesn't, because adding many back takes longer.
- **Pinned projects:** Control-click a project in either list and choose **Pin project** or **Unpin project**. (December 26, 2026)
  - Pinned projects have a heading of their own above "Not running", so they need no icon. Without any pins, there's no heading.
  - Running goes first, pinned or not. A pinned project that's running or closed has a small grey pin after its name, because its heading doesn't say that it's pinned. It goes back under "Pinned" when it stops.
- **Settings:** a standard Mac Settings window, with where Wyskr shows, whether it opens at login, the panel's shortcut, how projects are grouped, which browser opens server addresses, whether quitting stops servers, whether it notifies about crashes, whether it checks GitHub for new commits and new versions, and the folders it watches. (December 26, 2026)
  - It shows in the menu bar and the Dock, or in only one of them. Both is the default, and it's never in neither, because then nothing would open it. Dragging its icon out of the menu bar puts it in the Dock.
  - Settings and Quit are always within reach: in the app's own menu when it's in the Dock, at the end of the panel when it's in the menu bar, and always in the window's gear button, together with About and **Check for updates…**. The gear stays wherever Wyskr shows, because a button that comes and goes with a setting looks like it's missing. (December 27, 2026)
  - Opening at login leaves the window closed.
  - **Open server addresses in** starts with **Default** and that browser's name in brackets, then lists the others by name. A chosen browser that's gone stays in the list as "not installed", and the line under it says where addresses open instead. There's no such line otherwise. (December 27, 2026)
  - **Check GitHub for new commits** and **Check for new versions of Wyskr** share a group, because they're the only settings that take Wyskr online. The line under the first says whose sign-in it uses. When the GitHub CLI is missing or signed out, that line says what to do.
  - **Stop servers when Wyskr quits** starts off, and the line under it says what happens then. It shares a group with the crash notification, because both are about servers that Wyskr started. (January 2, 2027)
  - **Notify when a server crashes** starts on. When notifications for Wyskr are turned off on the Mac, a line under it says so, with a button that opens the right place in System Settings. (December 27, 2026)
- **Crash notification:** "dev:api crashed in driftwood", then the error's number. (December 27, 2026)
  - The crash comes before the project's name, because macOS cuts off a long title at the end. A start command that the person typed is only "Server".
  - It makes no sound, because Wyskr is calm. It also shows while Wyskr is in front, because another project may be open.
  - It goes away once the server starts again, its output is cleared, or Wyskr quits, because then there's nothing left to see.
- **New version:** **Get Wyskr 0.2.0**, with the new version's number, opens its release page. It's above **Open Wyskr** in the panel and the right-click menu, under the window's list, in Wyskr's own menu and the gear button, and in Settings. (December 27, 2026)
  - In Settings, the line under the switch always says what the check does, and a row under it says what it found: a newer version, that this is the latest one and when it checked, or that GitHub didn't answer.
  - A refresh button at the end of that row checks again, and the answer shows in the row, with no alert. It's an arrow without text, and it's off until the answer comes. While Wyskr asks, it shows the same spinner as **Refresh**. It stays last, after **Get Wyskr 0.2.0**, so it doesn't move when a check finds a newer version. (January 1, 2027)
  - In the panel and under the list it's teal, like the other links. It has no badge and no notification, because an update can wait.
  - It stays until the person updates or turns the check off, and there's nothing in its place otherwise.
- **Check for updates…:** asks GitHub right away, from the right-click menu, Wyskr's own menu, and the gear button. The panel leaves it out to stay a quick look, and Settings has its own button for it. (December 27, 2026)
  - The answer is always a Mac alert, because the person asked and is waiting: a newer version with **Get Wyskr 0.2.0** and **Not now**, that this is the latest one, or that GitHub didn't answer. Until then, the item is grey and says "Checking for updates…".
  - It stays beside **Get Wyskr** when a newer version is already known, so the menus don't change and an even newer one can be found.
- **About:** a small window with Wyskr's icon, name, version, and one sentence on what it does, then the Fluffy Pixel logo. It opens from the app's own menu when Wyskr is in the Dock, and from the window's gear button. (December 26, 2026)
  - The logo is Fluffy Pixel's own file, never redrawn or recoloured to match Wyskr. In light mode it's the file's dark brown, and in dark mode it has the colours from fluffypixel.ca, because the brown can't be seen there.
  - The logo is 15 by 5 pixels, so its size is a multiple of that, which keeps its edges sharp.
- **A server that closed:** a red icon with ordinary text beside it, because red text is too faint on the panel. On a selected row filled with the accent colour, the icon turns white, because red is hard to see there.
- **Server row:** the same in both, except that only the window has a button for a running server's output, just before the address. The panel is for a quick look, so there only a server that closed by itself opens its output. A round button starts or stops the server, and it's filled with the accent colour while the server runs. The address ends at the right edge, in line with the dividers in the panel. (December 26, 2026)
  - A server started outside Wyskr takes its script's place in the list when Wyskr knows the script. One with several addresses lists them under each other in the same row. (December 26, 2026)
  - **Start…** is one row at the end that opens a menu of the scripts that aren't running, with a small arrow that sets it apart from a server. It appears while something from outside Wyskr is running and there are several such scripts, or Wyskr can't tell which script that server came from. A play button for each would look like more servers, and could start a second copy of one that's already running.
- **Start command:** a project with no servers says so in the window, with **Set start command…** beside it. That's the only place that brings it up, besides the project's Control-click menu in the list, because many projects have nothing to serve. In the panel, those projects have a folder icon where others have a start button. (December 26, 2026)
  - The project's own scripts come first, each with what it runs, because picking one is easier than typing. A field under them takes any other command.
  - Once it's set, the server's row looks like any other, and **Change start command…** beside the "Servers" heading changes or removes it.
- **Sync marks:** every Git project has a mark at the right edge, in the panel and the window's list, so nobody has to open a project to see whether it's synced. Every mark is a symbol in a soft, pale circle, and none is solid, so a full list stays calm. The shape says as much as the colour, for people who can't tell the colours apart. (December 26, 2026)
  - **Synced:** a green tick in a soft green circle. The tick uses GitHub's own green, `#1A7F37` in light mode and `#3FB950` in dark.
  - **Something to do:** a soft grey circle with a pencil for uncommitted changes, an arrow for commits to push or pull, or a crossed-out cloud for no remote branch. It's grey because this is everyday work. A project with changes and something else to do has two marks.
  - **Commits to push and pull:** both arrows in a soft yellow circle, because the branch and its remote have gone separate ways and a plain push won't work. It's the only yellow mark. The arrows are `#7A5200` in light mode and `#FFD84D` in dark, because plain yellow is hard to read on the pale circle.
  - **Checked on GitHub:** a check counts like a fetch, and the line says "checked" where it would say "fetched". New commits on GitHub get the arrow for something to pull, without a number.
  - **Can't tell:** a soft grey circle with a clock when the last fetch or check is over a day old, or a question mark when Git has nothing to compare with. A project only counts as synced within a day of a fetch or a check, because Wyskr can't see anything newer.
  - **On a selected row:** the symbol turns white, because its own colour is hard to see there. The yellow mark keeps a pale yellow circle with dark arrows, because a see-through yellow looks green over the teal.
  - Red stays for a server that closed by itself, because having a commit to push is normal.
- **Status lines:** the line under a project's name has the same words in the panel and the window's list. What there is to do is darker than the rest, so a project that needs attention stands out. (December 26, 2026)
  - When the line is too long, the counts to push and pull turn into arrows. After that, "fetched 2h ago" becomes "2h ago", so the age is the last part to go. The tooltip always has the full path, the branch, and the whole status. The list is at least 250 points wide, because less than that cuts off the age.
- **Loading:** grey bars and circles stand in for what Wyskr hasn't read yet, in the same places and row heights as the real content, so nothing moves when it arrives. They only cover a first reading, because a later refresh or GitHub check keeps the real content in place. (December 26, 2026)
  - What Wyskr knows shows right away. It remembers the names of the projects it found last time, so only the first search of a watched folder shows whole rows of placeholders.
  - They stay hidden for the first 0.3 seconds, because loading usually takes less and a flash is worse than a short blank. Then they fade in, and slowly dim and brighten together. With Reduce Motion on, they stay still.
  - After about 5 seconds, words like "Reading Git…" take their place, so a slow drive doesn't look like a frozen app. The rows keep their places, and when no project is known yet, only the heading changes to words. When Git gives up, the row says "Git couldn't read this project".
  - A group's heading waits until Wyskr has looked for servers, and so does the window before it opens the first project, because a project with a running server goes first.
- **Busy:** when Wyskr is getting something for a project that's already on screen, a grey line circles its mark, in the panel, the window's list, and the project's details. The mark and the words stay as they were until the answer comes, and nothing moves. (December 26, 2026)
  - Words say what it's doing, "Checking GitHub…" or "Reading Git…", in the panel's title row and beside the open project's status in the window, where there's always room.
  - A GitHub check shows from start to end, because it takes 2 to 3 seconds with about 20 projects. Only the projects it asks about get the line, so it's clear which ones are on GitHub.
  - Reading Git again shows only after a second. It usually takes less than half of one and happens every few seconds, so showing each one would flicker all day.
  - The line is grey, because being busy is neither good nor bad. It's thin and half strength, fades out behind itself, and goes around once every two seconds, because a check often covers most of the list at once. Don't make it fainter, or a check is easy to miss. With Reduce Motion on, it's a dotted ring that stays still, because a solid one looks like another kind of mark.
- **Refresh:** an arrow beside **+**, in the same place in the panel and the window. It isn't there when there are no projects, because there's nothing to read. (January 1, 2027)
  - The Mac's own small spinner takes the arrow's place while Wyskr works, for at least 0.8 seconds, because most refreshes are too quick to see. Then a tick shows for a moment, because often nothing in the list changes. Nothing around it moves. With Reduce Motion on, the arrow stays and is only grey.
  - Each icon blurs into the next with the Mac's own blur transition, in about a third of a second, because switching at once looked abrupt. With Reduce Motion on, nothing blurs, and the tick and the arrow only fade in. (January 1, 2027)
  - When GitHub was asked and there's no answer, it shows an exclamation mark in a circle instead of the tick, and "Couldn’t check GitHub" takes the place of "Checking GitHub…" for about 4 seconds. A check that Wyskr does by itself still says nothing, because nobody is waiting for it.
- **Questions:** they take the panel's place, because the panel closes when another window opens. In the window they're sheets.
- **Opening a window or dialog from the panel:** the panel closes first, because it floats above them and would cover part of it.
- **Adding projects:** **+** opens the folder dialog right away, because Wyskr works out what was picked, as [PRODUCT.md](PRODUCT.md) says. (December 26, 2026)
  - A message says how many projects were added, or that there were none, and offers what's left to choose. It's a Mac alert, because the panel is closed by then.
  - There's no message when every folder picked was a new project itself, because the list already shows it.
  - Dropping folders on the window or the Dock icon does the same as **+**. While folders are over the window, an accent outline and a label like "Add “driftwood”" show that it takes them. Nothing shows for a file, because the window doesn't take one. The panel doesn't take drops, because it closes when you click in Finder. (December 26, 2026)
- **Removing a project:** Control-click it. One found in a watched folder says which folder and offers to remove that, with a question that says how many projects leave the list. Settings lists every watched folder with the same way to remove it, because one with no projects has nothing to Control-click. (December 26, 2026)

## Icons

The brand is a black cat lit from behind, calm and a little aloof.

- **App icon:** In Peek, the black cat looks to the right from the bottom of the icon. Keep the ears and eyes easy to see at Dock size. Edit the layers in `Wyskr/AppIcon.icon` with Apple’s Icon Composer. The head, ears and eyes use separate Liquid Glass layers so macOS draws the reflections. Keep the forehead free of painted highlights. Keep the whiskers flat because glass makes them look thick. The teal glow sits behind the cat in the default and dark versions. Clear and tinted versions use the system background. (December 26, 2026)
- **Menu bar icon:** macOS sets the colour of Peek’s cropped face. Both versions have rounded cheeks and a closed lower edge with no line extending past the sides. When no server is running, the cat is an outline with closed eyes. When a server runs, the cat is solid with open eyes. (December 26, 2026)
- **Not in either icon:** orange, a letter W, or a W-shaped mouth, because another cat app's icon already looks like that.
- **Inside the app:** SF Symbols.

## Voice

Wyskr sounds like its cat: calm and a little dry. It tells you what's going on in a few words and leaves the rest to you.

- **Say the fact first.** "3 changes" or "2 to pull". Leave out "Heads up", "Great news", and exclamation marks.
- **Use the words developers already use,** like branch, commit, port, and server. Explain only what Wyskr does differently, like never fetching.
- **Say what Wyskr doesn't know.** A comparison with a remote always says when the project was last fetched or checked, because Wyskr can't see anything newer.
- **Name the exact program, project, or folder.** Ask "Stop node?" with its folder under it, because stopping the wrong one could lose work.
- **Say what happened and what to do next when something fails.** Don't blame the person or say "Oops".
- **Keep the cat in the pictures.** No meows, paws, or purring in the words. A dry line is fine on an empty screen once the fact is said, but never in an error or a question about stopping a server.

| Where | Write | Not |
|---|---|---|
| A project with nothing to commit | No changes | You're all caught up! |
| Behind the remote | 2 to pull · fetched 3h ago | Your branch is out of date |
| Synced | Synced as of 3h ago | Up to date |
| Starting a server | Start server | Launch |
| Stopping a server Wyskr didn't start | Wyskr didn't start this one. Stopping it also closes everything it started, and any unsaved work in it is lost. | Are you sure? |
| A server that won't close | node is still running. It didn't close when asked. Stop it from where you started it. | Oops! Something went wrong |
| No projects | No projects yet | It's lonely in here |

Buttons are a verb and a noun, like "Start server", and the same action has the same words everywhere. "Cancel", "Done", and "Quit" stay as macOS has them. On screen, use curly quotes and apostrophes, and "…" when a button opens another step.

## Direction

Ali's feedback, written as rules for new work. Each rule has the date and what prompted it in brackets. When a newer rule replaces an older one, edit the old line.

- Give Wyskr a light brand on a native Mac look, and don't build a full brand with its own type and colours across the app. (December 25, 2026, choosing the brand at setup)
- Make the brand about a cat, shown as a face. (December 25, 2026, choosing the direction)
- Keep the cat realistic. Big round eyes, a pink nose, and thick whiskers look too cartoonish. (December 25, 2026, on the first drawing)
- Design the app icon using Liquid Glass. (December 26, 2026, on the first icon in the app)
- Put running projects first, with a list beside one project's details in the window. (December 26, 2026, choosing between three layouts)
- Make the menu bar panel look like the Mac's own Wi-Fi menu, with dividers. (December 26, 2026, on that layout)
- Leave no empty space at the end of a server row. Its address lines up with everything else on the right edge. (December 26, 2026, on the panel)
- Show at a glance what's synced and what isn't, without opening a project. (December 26, 2026, on the panel and the window's list)
- Use green, yellow, and red only for what they normally mean, and grey for the rest. Yellow on everyday work makes it feel like it wants attention. (December 26, 2026, on the sync marks in the app)
- Use soft circles for every sync mark, even the yellow one. (December 26, 2026, on the grey marks)
- Make every row in the window's list the same height. (December 26, 2026, on a list that mixed one and two lines)
- Show each running server once, under the name of the script that started it, and don't list scripts beside it as if they were more servers. (December 26, 2026, on a project whose servers were started outside Wyskr)
- Show a skeleton while everything loads, not blank space or a list that says "Not running" too early. (December 26, 2026, asking for a loading state)
- Show when Wyskr is getting something, on the projects it's about. (December 26, 2026, on a GitHub check that showed nothing)
- Keep the line that circles a mark subtle, and leave the marks and the placeholders as they are. (December 26, 2026, on marks that faded instead of having the line)
- Give people one way to add, and let Wyskr work out what the folder is. Don't make them choose between a project and a parent folder. (December 26, 2026, on the panel's + menu)
- Let people select several projects in the window with Shift, Command, and the other usual keys. (December 26, 2026, on the window's list)
- Don't change the right side while several projects are selected. The Control-click menu is enough. (December 26, 2026, on a view that said how many were selected)
- Make the localhost addresses teal, not the Mac's link blue. (December 26, 2026, on the panel in light and dark)
- Use the Mac's own spinner in a refresh button, and don't spin its arrow. (January 1, 2027, on the arrow that turned)
- Blur one icon into the next in a refresh button, instead of switching at once. (January 1, 2027)
