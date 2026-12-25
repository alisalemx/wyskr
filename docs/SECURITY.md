# Wyskr security

This says what needs protecting and how. The risks are kept privately. Ask Ali before a choice that depends on one.

To report a problem, see [.github/SECURITY.md](../.github/SECURITY.md).

## What needs protecting

| What | Who can see or change it | What happens if it gets out or breaks |
|---|---|---|
| The person's projects | Only the person. Wyskr reads their Git status. | Work could be changed or lost. |
| Project names, folder paths, branch names, and server output | Only the person, on their own Mac. | It could show unreleased work or a secret that a server printed. |
| The person's running programs | Only the person. Wyskr stops a server only when they ask. | Stopping the wrong program could lose work. |

## Protections

- **Git is read-only.** [PRODUCT.md](PRODUCT.md) says how. Wyskr also runs Git through macOS's `sandbox-exec`, which stops it from writing a file, using the network, or starting another program. If a future macOS drops `sandbox-exec`, Wyskr shows no status instead of reading without it.
- **Reading Git never runs a project's own programs.** Git lets a project's settings name helper programs, and Wyskr blocks them. A project that relies on one, like Git LFS for large files, may show a slower or less exact status.
- **A server starts or stops only when the person asks.** Nothing found in a project's files runs by itself.
- **The person approves a server's command before its first start.** Wyskr shows the command and the project scripts it runs, once for each server, and asks again if any of that changes. A yes for one server doesn't cover another in the same project. It can't tell whether the project's code is safe.
- **Stopping a server Wyskr didn't start needs a confirmation.** [PRODUCT.md](PRODUCT.md) says how.
- **Server output is never saved to a file,** because it can contain passwords or keys. Wyskr shows recent output while it's open and forgets it on quit, so errors from before then can't be looked up. Quitting Wyskr also stops the servers it started, because their output has nowhere to go.
- **Outside code stays at a minimum,** because Wyskr runs without the App Sandbox. [AGENTS.md](../AGENTS.md) says why.
- **Everything stays on the Mac.** Wyskr has no account, server, or analytics.

## Ask Ali first

- Anything that would change a project or its Git data
- Any connection to the internet, including analytics, crash reports, and automatic updates
- Starting a server without the person asking
- Asking for a macOS permission or an administrator password
- Publishing a release
