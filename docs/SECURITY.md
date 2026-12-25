# Whisker security

This says what needs protecting and how. The risks are kept privately. Ask Ali before a choice that depends on one.

To report a problem, see [.github/SECURITY.md](../.github/SECURITY.md).

## What needs protecting

| What | Who can see or change it | What happens if it gets out or breaks |
|---|---|---|
| The person's projects | Only the person. Whisker reads their Git status. | Work could be changed or lost. |
| Project names, folder paths, branch names, and server output | Only the person, on their own Mac. | It could show unreleased work or a secret that a server printed. |
| The person's running programs | Only the person. Whisker stops a server only when they ask. | Stopping the wrong program could lose work. |

## Protections

- **Git is read-only.** [PRODUCT.md](PRODUCT.md) says how.
- **A server starts or stops only when the person asks.** Nothing found in a project's files runs by itself.
- **Everything stays on the Mac.** Whisker has no account, server, or analytics.

## Ask Ali first

- Anything that would change a project or its Git data
- Any connection to the internet, including analytics, crash reports, and automatic updates
- Starting a server without the person asking
- Asking for a macOS permission or an administrator password
- Publishing a release
