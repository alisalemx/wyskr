# Releasing Wyskr

Releases are on [GitHub Releases](https://github.com/alisalemx/wyskr/releases). An assistant makes one with the [`release` skill](../.agents/skills/release/SKILL.md) when Ali asks for it, and nothing is published without Ali's yes.

## Version numbers

A version has three numbers, like 0.2.1. The first release is 0.1.0. (December 26, 2026)

- **The middle number goes up** when something is new or works differently, and the last number goes back to 0.
- **The last number goes up** when a release only fixes problems.
- **The first number stays 0** while Wyskr is early. It becomes 1 when Ali calls it finished.

The version is `MARKETING_VERSION` in [project.yml](../project.yml), and that's the only place to change it. It stays at the last release until the next one is being prepared. Each release has a Git tag with a `v` in front, like `v0.2.1`, which GitHub makes when the release is published.

macOS also wants a build number that only goes up. The release script uses the number of commits, so nobody has to keep count.

## How a release is made

`release.sh`, in the skill's folder, does the work. It makes a clean copy of the current commit, runs the tests, builds the app for Apple silicon and Intel, and packs it as `Wyskr.zip`. Then it unpacks that zip and checks the app inside. It only publishes when it's told to, and only the latest commit on `main`.

- **It runs on Ali's Mac.** The only thing it needs from GitHub is somewhere to put the file, and a signing key would never have to leave the Mac. The cost is that a release can't be made from anywhere else.
- **The download is a zip.** It opens with a double-click, and a disk image would add steps for the person and for the script. The file has the same name in every release, so the README's download link always gets the latest one.
- **It never goes out marked as a pre-release,** because GitHub's "latest" link skips those. The 0 at the front and the notes say that Wyskr is early.
- **No private details go in.** The clean copy is outside the home folder, and the script stops if the app has a path from this Mac in it. The release does show the GitHub account that published it.

## Signing

Wyskr goes out without Apple's paid developer membership for now. (December 26, 2026) It has a signature that shows whether the file is intact, but not who made it, so macOS blocks it the first time, until the person allows it in System Settings. Every new version counts as a new app to macOS, so people probably have to allow it, and its access to folders, again.

Joining later costs US$99 a year and takes away that warning. Before that:

- **Ali chooses the name people can see.** An individual membership puts the person's legal name in the app's signature, where anyone can read it, and it can't be taken back from a version that's out. A company's name needs a registered company.
- **The signing key and the notarization password go in the Mac's keychain.** Notarization is Apple's malware check on an app. The key and password never go in this repo or in GitHub's settings.
- **The script needs three more steps:** signing with that key, sending the app to Apple to be notarized, and attaching Apple's approval to the app before the final zip.

## When a release is bad

- **Fix it with a new version.** Never replace the file or move the tag of a release that's out, because two different apps would have the same version.
- **If it could do harm, take it off "latest" first.** Ask Ali, then mark it as a pre-release and say what's wrong at the top of its notes. The download link goes back to the version before it. When there isn't one, take the download section out of the README until the fix is out.

## How people find out about updates

Wyskr can check GitHub Releases for a newer version and link to it, once the person turns that on in Settings, or when they choose **Check for updates…** in its menus. [PRODUCT.md](PRODUCT.md) says how it works, and [SECURITY.md](SECURITY.md) what it sends. (December 27, 2026) Version 0.1.0 doesn't have the check.

- **It goes by the tag of GitHub's "latest" release,** so a tag has to be a `v` and three numbers. Wyskr ignores any other.
- **Anyone can also hear about releases from GitHub,** with **Watch**, then **Custom**, then **Releases**.
