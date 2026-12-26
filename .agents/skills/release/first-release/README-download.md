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

To update, quit Wyskr, which stops the servers it started, and replace it with the new version. macOS will probably ask you to allow the new version, and its access to your folders, again. Wyskr doesn't look for updates, so to hear about them, choose **Watch**, then **Custom**, then **Releases** at the top of this page.

### What it asks for

- **Git.** Wyskr uses the Git from Homebrew or Apple's developer tools. Without it, you still see your servers.
- **Access to your folders.** macOS may ask when a project is in Desktop, Documents, or Downloads, or on an external or network drive. If you say no, Wyskr can't read that project. You can change your answer in **System Settings > Privacy & Security > Files & Folders**.
- **Your approval before it runs a command.** The first time you start a server, Wyskr shows the command and asks. It asks again if the command changes. The server is your project's own code, so macOS may show a request from it under Wyskr's name.
- **The GitHub CLI, only if you want it.** Checking GitHub for new commits is off until you turn it on in Settings, and it needs `gh` installed and signed in.

Opening at login is off until you turn it on in Settings. You don't need a Wyskr account, there are no analytics, and Wyskr itself never asks for an administrator password. It doesn't ask for Full Disk Access either.

### Remove it

Turn off **Open at login** in Settings if you turned it on, quit Wyskr, and move it to the Trash. Your projects stay as they are. Wyskr's own settings are in one small file, `~/Library/Preferences/ca.fluffypixel.wyskr.plist`, which you can delete too.
