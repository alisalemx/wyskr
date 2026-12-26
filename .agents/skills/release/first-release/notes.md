This is the first version of Wyskr, a Mac app that shows the Git status of your projects and which dev servers are running, and starts and stops those servers. It's early, so expect rough edges, and please [open an issue](https://github.com/alisalemx/wyskr/issues) when you find one.

- See each project's branch, its uncommitted changes, and what there is to push or pull, from the menu bar or in a window.
- Start and stop dev servers, including ones you started somewhere else.
- Add a whole folder of projects at once, pin the ones you use most, and group them by what's running or by Git status.
- Check GitHub for new commits, if you turn that on in Settings.

Wyskr only reads Git. It never commits, pulls, pushes, or fetches.

## Install it

You need macOS 26 or later. Download `Wyskr.zip`, open it, and drag Wyskr to your Applications folder.

macOS blocks Wyskr the first time you open it, because it isn't notarized by Apple yet. After you try to open it, go to **System Settings > Privacy & Security** and click **Open Anyway**. macOS may also ask before Wyskr reads projects in folders like Documents. The [README](https://github.com/alisalemx/wyskr#download) has the full steps, what Wyskr asks for, and how to remove it.
