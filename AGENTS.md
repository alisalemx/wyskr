# Whisker

**Visibility:** the GitHub repo `alisalemx/whisker` is public, so anyone can read its files, commit messages, and history.

Whisker is a Mac app that shows the Git status of your projects and which dev servers are running, and starts and stops those servers. It's a public, open source app made by Fluffy Pixel and downloaded from outside the Mac App Store. It has a menu bar panel for a quick look and a full window with more room.

## Where things live

| File or folder | What it holds |
|---|---|
| [docs/PRODUCT.md](docs/PRODUCT.md) | Who it's for, what's in scope, and the product principles. Read it before deciding what to build. |
| [docs/DESIGN.md](docs/DESIGN.md) | How it looks and why, and Ali's feedback as rules. Read it before designing anything. |
| [docs/SECURITY.md](docs/SECURITY.md) | What needs protecting and how. Read it before a choice about access, data, keys, or publishing. The risks are kept privately, so ask Ali before a choice that depends on one. |
| `Whisker/` | The app, in Swift and SwiftUI. |
| `project.yml` | The source of the Xcode project. XcodeGen makes `Whisker.xcodeproj` from it, and Git ignores that file so parallel branches don't conflict over it. |
| `.agents/skills/` | The project's own skills. Use `verify` to check that a change works, and `explainer` when Ali asks how something here works or wants it explained to someone else. `.claude/skills` links here for Claude Code. |

## Run it

It needs Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

- **Build:** `xcodegen && xcodebuild -project Whisker.xcodeproj -scheme Whisker -derivedDataPath build -quiet build`
- **Open:** `open -g build/Build/Products/Debug/Whisker.app`. The `-g` keeps it from coming in front of what Ali is doing.
- **Run `xcodegen` again** in a new worktree, and after changing `project.yml` or adding, moving, or deleting a file.

The build is signed for the Mac that made it, so it needs no Apple account. A release will need Apple's paid developer membership.

## Tasks

Tasks and open questions are in [GitHub Issues](https://github.com/alisalemx/whisker/issues), so Ali can follow them from a phone. Don't keep a second list in the repo, because it goes out of date.

- **Keep issues current as you work.** Look for one before opening another, mark it `in progress` when you start, and comment on what you finish, decide, or find.
- **Write them in plain words:** what it is, then a short list under "Done means".
- **Use `blocked`** for an issue waiting on another, and name that one. Use **`needs ali`** for one only Ali can decide or judge, and leave it open until Ali has.
- **Put decisions in the docs** and link to them from the issue, because later sessions don't read closed issues.
- **Give planned work an issue,** even when its brief is in a doc.
- **Keep private details, passwords, and keys out.** Anyone can read the issues, and editing one doesn't erase what it said. Never open one about an unfixed weakness. Tell Ali instead.

## Working in parallel

- **Give each session its own worktree and branch,** in `.claude/worktrees/`, which Git ignores. Run at most three at once.
- **Close only the copy of Whisker you opened,** by its process ID, because another session or Ali may have one open.

## Rules

- **Whisker only reads Git and never changes a project,** until Ali says otherwise. [PRODUCT.md](docs/PRODUCT.md) says what that covers.
- **Keep the App Sandbox off.** A sandboxed app can't read other projects' folders freely or run their dev servers.
- **Check a change for private information before committing.** This covers files, commit messages, and issues, and includes personal details and keys.
- **Verify before calling it done.** After a change to how something behaves, run the `verify` skill in `.agents/skills/verify/` before telling Ali it works or committing.
- **Keep the skills current.** When a change alters how the project runs, its main parts, or what a check should show, update `verify` and `explainer` in the same change.
- **Write a decision in one place,** with its reason in a clause, and link to it from anywhere else. When it changes, edit the old line and add the date.
- **Keep instructions in `AGENTS.md`** and don't add a `CLAUDE.md`, because Claude Code would stop reading this file.

This project was set up with Ali's `project-setup` skill. To add a file, a skill, or design work, use it again.
