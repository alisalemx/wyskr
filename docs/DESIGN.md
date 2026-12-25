# Wyskr design

Wyskr looks native to the Mac and feels calm. It uses Apple's own controls and typeface, with a light brand on top: an app icon, a menu bar icon, one accent colour, and a short guide to how it sounds.

## Colour

The accent colour is teal, from the app icon's background: `#0B7A7C` in light mode and `#138284` in dark, both with white text on them. It stays apart from the green, yellow, and red that show status. macOS uses it when a person's accent colour is set to Multicolour, and their own choice wins otherwise. Everything else is a system colour.

## Typography

The system typeface and Apple's text styles.

## Layout and components

- **Menu bar panel:** for a quick look and for starting or stopping a server. Layout: TBD.
- **Window:** more room for each project's details. Layout: TBD.

## Icons

The brand is a black cat lit from behind, calm and a little aloof.

- **App icon:** `Wyskr/AppIcon.icon`, with a light and a dark version. macOS makes the tinted and clear ones from them. Each version is drawn in `design/`, and the icon holds the cat and its background as separate 1024-pixel images exported from there.
- **Menu bar icon:** the same head and whiskers in one colour, which macOS sets to suit the menu bar. The cat is an outline with closed eyes when nothing is running, and solid with open eyes when a server is.
- **Not in either icon:** orange, a letter W, or a W-shaped mouth, because another cat app's icon already looks like that.
- **Inside the app:** SF Symbols.

## Voice

Wyskr sounds like its cat: calm and a little dry. It tells you what's going on in a few words and leaves the rest to you.

- **Say the fact first.** "3 changes" or "2 behind". Leave out "Heads up", "Great news", and exclamation marks.
- **Use the words developers already use,** like branch, commit, port, and server. Explain only what Wyskr does differently, like never fetching.
- **Say what Wyskr doesn't know.** A comparison with a remote always says when the project was last fetched, because Wyskr can't see anything newer.
- **Name the exact program, project, or folder.** Ask "Stop node?" with its folder under it, because stopping the wrong one could lose work.
- **Say what happened and what to do next when something fails.** Don't blame the person or say "Oops".
- **Keep the cat in the pictures.** No meows, paws, or purring in the words. A dry line is fine on an empty screen once the fact is said, but never in an error or a question about stopping a server.

| Where | Write | Not |
|---|---|---|
| A project with nothing to commit | No changes | You're all caught up! |
| Behind the remote | 2 behind · last fetched 3 hours ago | Your branch is out of date |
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
