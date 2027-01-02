# Wyskr

Wyskr is a Mac app that shows the Git status of your projects and which dev servers are running, and lets you start and stop those servers. You can use it from the menu bar or in a full window.

<img src="docs/pictures/window-dark.png" width="964" alt="The Wyskr window. On the left is a list of seven projects, two with servers running, two pinned, and three others, each with its Git status and an icon that shows whether it's synced. On the right is the open project, driftwood, which is synced, with its two running servers, their addresses, and the output of one of them.">

Wyskr is still at an early stage, and you can follow the work in [Issues](https://github.com/alisalemx/wyskr/issues).

## Download

**[Download Wyskr](https://github.com/alisalemx/wyskr/releases/latest/download/Wyskr.zip)**

[![The latest version](https://img.shields.io/github/v/release/alisalemx/wyskr?label=latest&color=0B7A7C)](https://github.com/alisalemx/wyskr/releases/latest)

You need macOS 26 or later, on a Mac with Apple silicon or Intel. What changed in each version is on the [releases page](https://github.com/alisalemx/wyskr/releases).

### Install it

1. Open `Wyskr.zip` if your browser hasn't already, and drag Wyskr to your Applications folder.
2. Open Wyskr. macOS says it can't check the app for malware, because Wyskr isn't notarized by Apple yet. Click **Done**, not **Move to Trash**.
3. Go to **System Settings > Privacy & Security**, scroll down to **Security**, and click **Open Anyway**. The button is there for about an hour after you try to open the app.
4. Enter your password when macOS asks for it.

Only do this with a copy from this page. If you'd rather not, you can [build Wyskr yourself](#build-it) from the same code.

To update, quit Wyskr, which stops its servers in version 0.2.0 and earlier, and replace it with the new version. macOS will probably ask you to allow the new version, and its access to your folders, again. To hear about new versions, choose **Watch**, then **Custom**, then **Releases** at the top of this page. In versions after 0.1.0, you can also right-click the cat in the menu bar and choose **Check for updates…**, or turn on **Check for new versions of Wyskr** in Settings to have Wyskr check for you.

### What it asks for

- **Git.** Wyskr uses the Git from Homebrew or Apple's developer tools. Without it, you still see your servers.
- **Access to your folders.** macOS may ask when a project is in Desktop, Documents, or Downloads, or on an external or network drive. If you say no, Wyskr can't read that project. You can change your answer in **System Settings > Privacy & Security > Files & Folders**.
- **Your approval before it runs a command.** The first time you start a server, Wyskr shows the command and asks. It asks again if the command changes. The server is your project's own code, so macOS may show a request from it under Wyskr's name.
- **Notifications.** macOS asks the first time you start a server, so Wyskr can tell you when one crashes. If you say no, everything else works the same.
- **The GitHub CLI, only if you want it.** Checking GitHub for new commits is off until you turn it on in Settings, and it needs `gh` installed and signed in.

Opening at login is off until you turn it on in Settings. You don't need a Wyskr account, there are no analytics, and Wyskr itself never asks for an administrator password. It doesn't ask for Full Disk Access either.

### Remove it

Turn off **Open at login** in Settings if you turned it on, stop any servers you started from Wyskr, quit it, and move it to the Trash. Your projects stay as they are. Wyskr's own settings are in one small file, `~/Library/Preferences/ca.fluffypixel.wyskr.plist`, which you can delete too.

## What it does

Drop a project, or a folder that holds several, on the window or the Dock icon, or pick it with the **+** button. Wyskr shows the branch each one is on, its uncommitted changes, and any commits to push or pull. A green tick means the project is synced. New Git projects in that folder show up by themselves. To keep a project near the top of the list, Control-click it and choose **Pin project**.

The servers come from each project's `package.json`. Wyskr lists every script named `dev` or starting with `dev:`, or `start` when there's no `dev`, and gives each one a button to start or stop it. If a project's server starts another way, open the project in the window and choose **Set start command…** to pick one of its scripts or type a command. Before a server's first start, you see the command and approve it. In versions after 0.2.0, the servers you start from Wyskr keep running after you quit it, and show up again the next time you open it. To stop them together with Wyskr, turn on **Stop servers when Wyskr quits** in Settings.

If one of those servers crashes, you get a notification, and clicking it shows the server's last output. You can turn that off in Settings.

To open the menu bar panel from any app, set a **Panel shortcut** in Settings.

A server you started outside Wyskr, like from a terminal or an editor, shows up too. You can open its address, and stop it once you confirm. Addresses open in your default browser, or in another one you pick in Settings.

<img src="docs/pictures/panel-dark.png" width="424" alt="The Wyskr menu bar panel. The projects with running servers are at the top, with a stop button and an address for each server. Two pinned projects are under them, then the others, most with a start button. Every project shows its branch and what there is to commit, push, or pull.">

## What it leaves alone

Wyskr only reads Git. It has no commit, pull, or push buttons, and it never fetches, so what it says about your remote is as old as your last fetch. It shows when that was, or says that Git has no record of it.

It also stays offline unless you choose **Check for updates…** in a menu, which asks GitHub once, or turn on one of two checks in Settings. **Check for new versions of Wyskr** asks GitHub about once a day and links to a newer version when there is one. It doesn't need an account, and it never installs anything. **Check GitHub for new commits** uses your sign-in from the [GitHub CLI](https://cli.github.com) and tells you when a branch has commits you haven't fetched.

## Build it

You need macOS 26 or later, Xcode 26 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen). In this repo's folder, run:

```bash
xcodegen
open Wyskr.xcodeproj
```

Then press Run in Xcode. You don't need an Apple developer account.

## Licence

The code is under the [MIT licence](LICENSE). The Wyskr name and icon and the Fluffy Pixel logo aren't part of it, so please give your own version a different name and icon, and leave the logo out.

Made by [Fluffy Pixel](https://fluffypixel.ca).
