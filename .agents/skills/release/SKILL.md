---
name: release
description: Make a release of Wyskr and put it on GitHub Releases, or build and check one without publishing it. Use it when Ali asks to release Wyskr, ship a new version, or try the release process, and when a release that's out has a problem. Not for building the app to work on it, which is in AGENTS.md.
argument-hint: "[the version, or 'test' to publish nothing]"
---

# Release Wyskr

[RELEASING.md](../../../docs/RELEASING.md) says what the version numbers mean, why it works this way, and what to do about a bad release. Read it first.

**Only publish when Ali has said yes to this version and has seen its notes.** People can download it right away, and a version that's out can't be taken back. That includes tags and drafts.

To try it, commit, then run `.agents/skills/release/release.sh` by itself. It takes about a minute, opens nothing on screen, and leaves `Wyskr.zip` in `build/release/`.

## Steps

1. **See what changed.** Read the pull requests merged since the last tag and choose the next version from the rules in RELEASING.md.
2. **Check that it works.** Run the `verify` skill on what changed since the last release. Tell Ali what still needs the screen. The released app is built differently from the one used while working, so when Ali says it's a good time, open the one from the zip once too.
3. **Write the notes** in `build/release-notes.md`, which Git ignores. The voice is in [DESIGN.md](../../../docs/DESIGN.md).
   - Say what's new first, then what's fixed, in the words a person using Wyskr would use. Leave out changes they can't see, and headings with nothing under them.
   - End with how to install it, in two or three lines, and a link to the README's download section. Say what macOS will ask on the first open.
   - Leave out private details, and don't describe a weakness that people still have.
4. **Raise the version** in `project.yml`, if it changed, and get that into `main` through a pull request.
5. **Run the script by itself** on the latest `main`, and fix whatever stops it.
6. **Show Ali** the version, the notes, and the result of the checks, and ask whether to publish.
7. **After Ali's yes,** run `.agents/skills/release/release.sh --publish build/release-notes.md`. It builds and checks again, publishes, then downloads the file from GitHub to make sure it's the same one.
8. **Look at the release page and the README** on GitHub, and give Ali the link. Close or update the issues it finishes.

## The first release

`first-release/` has the notes and the README's download section, ready to go in.

- Use `first-release/notes.md` for step 3, after comparing it with what Wyskr does by then.
- Once the release is out, put `first-release/README-download.md` in the README in place of the paragraph that says there's no download yet. The README's links to a release don't work before that.
- In the same pull request, delete `first-release/` and this section, and take the sentence about it out of AGENTS.md.
