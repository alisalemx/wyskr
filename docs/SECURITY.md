# Wyskr security

This says what needs protecting and how. The risks are kept privately. Ask Ali before a choice that depends on one.

To report a problem, see [.github/SECURITY.md](../.github/SECURITY.md).

## What needs protecting

| What | Who can see or change it | What happens if it gets out or breaks |
|---|---|---|
| The person's projects | Only the person. Wyskr reads their Git status. | Work could be changed or lost. |
| Project names, folder paths, branch names, and server output | Only the person, on their own Mac. | It could show unreleased work or a secret that a server printed. |
| The person's GitHub sign-in | Only the person and GitHub. The GitHub CLI keeps it, and Wyskr never sees it. | Someone could read or change their repos. |
| The person's running programs | Only the person. Wyskr stops a server only when they ask. | Stopping the wrong program could lose work. |

## Protections

- **Git is read-only.** [PRODUCT.md](PRODUCT.md) says how. Wyskr also runs Git through macOS's `sandbox-exec`, which stops it from writing a file, using the network, or starting another program. If a future macOS drops `sandbox-exec`, Wyskr shows no status instead of reading without it.
- **Reading Git never runs a project's own programs.** Git lets a project's settings name helper programs, and Wyskr blocks them. A project that relies on one, like Git LFS for large files, may show a slower or less exact status.
- **Wyskr goes online only to ask GitHub two things,** whether projects have new commits and whether Wyskr has a newer version. Each has its own setting, and both are off until the person turns them on. The only other time is one check for a new version when the person chooses **Check for updates…**. (December 27, 2026)
- **Checking GitHub for new commits** works like this. (December 26, 2026)
  - Wyskr asks through the GitHub CLI, `gh`, which sends its own sign-in to github.com. Wyskr never reads, shows, stores, or logs that sign-in, and throws away anything `gh` says about an error.
  - A project only supplies the name of a GitHub repo and a branch, and Wyskr checks their form. The project's Git settings can't choose another host or start a program, because Git takes no part in the request. Git still runs offline, as above, to read those names and compare the answer.
  - It asks about every five minutes while the panel or the window is showing, and each time the person clicks the refresh button. With the setting off, that button stays offline. (January 1, 2027)
  - The request can only read. It asks for the branch's latest commit and nothing else.
  - It never asks the person to sign in. It skips the check when the keychain is locked, because macOS would ask for a password.
  - `gh` runs outside `sandbox-exec`, because it sometimes has to save a renewed sign-in. Wyskr turns off its usage reports and update checks.
- **Checking for a new version** sends GitHub one plain request, about once a day with the setting on, and each time the person chooses **Check for updates…** or, with the setting on, clicks the refresh button under it. (January 1, 2027)
  - It uses no sign-in and no `gh`, because anyone can read the releases. The request has nothing about the person, their projects, or their version of Wyskr. GitHub still sees the Mac's internet address, like any site does.
  - Wyskr only takes the version number from the answer, and only when it's three plain numbers. It makes the link to the release itself, so the answer can't send anyone to another site. The request can't be passed on to another host either.
  - It never downloads or installs anything. The person does that from the release page.
- **A server starts or stops only when the person asks.** Nothing found in a project's files runs by itself.
- **The person approves a server's command before its first start.** Wyskr shows the command and the project scripts it runs, once for each server, and asks again if any of that changes. A command the person set works the same way, even though they picked or typed it. A yes for one server doesn't cover another in the same project. It can't tell whether the project's code is safe.
- **A start command that the person sets stays in Wyskr's own settings,** never in the project. (December 26, 2026)
  - Wyskr never fills one in from a project's files by itself. The scripts it offers have plain names, so a name can't hold a command of its own.
  - When a typed command names one of the project's scripts, Wyskr shows what that script runs too. It can't see inside other files, like a `Makefile`, so a change there doesn't make it ask again.
- **Stopping a server Wyskr didn't start needs a confirmation,** also when several are stopped together. [PRODUCT.md](PRODUCT.md) says how.
- **Commands of running programs are never shown, saved, or logged,** because they can contain passwords or keys. Wyskr reads them to leave out tools and to find which script started a server. It keeps only the script's name, which it already has from the `package.json`. It never uses a program's environment variables.
- **Server output is never saved to a file,** because it can contain passwords or keys. Wyskr shows recent output while it's open and forgets it on quit, so errors from before then can't be looked up.
- **A server that keeps running after Wyskr quits still has its output read and thrown away.** Without that, it would close or hang the next time it prints. macOS's own `cat` does it, one for each server, writes to nowhere, and ends with the server. (January 2, 2027)
  - Wyskr saves which servers it left running in its own settings: each one's project, command, process IDs, and start times. It never saves any output.
  - The next time it opens, it only takes a program for one of these when both the process ID and the start time match, because macOS reuses the IDs.
- **The panel's shortcut never shows Wyskr what someone types.** macOS tells Wyskr only when those exact keys are pressed, so it needs no permission to watch the keyboard. (December 27, 2026)
- **A crash notification never has any of the server's output, or a command the person typed,** because macOS keeps notifications in a file of its own and either one can contain passwords or keys. It has the names of the script and the project, and the error's number. (December 27, 2026)
- **Outside code stays at a minimum,** because Wyskr runs without the App Sandbox. [AGENTS.md](../AGENTS.md) says why.
- **Everything else stays on the Mac.** Wyskr has no account, server, or analytics. With the check for new commits on, GitHub gets the names of repos and branches that are already there.

## Ask Ali first

- Anything that would change a project or its Git data
- Any connection to the internet other than the two GitHub checks, including analytics, crash reports, and downloading or installing updates
- Starting a server without the person asking
- Asking for a macOS permission or an administrator password
- Publishing a release
