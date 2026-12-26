# Wyskr

Wyskr is a Mac app that shows the Git status of your projects and which dev servers are running, and lets you start and stop those servers. You can use it from the menu bar or in a full window.

Wyskr only reads Git. It has no commit, pull, or push buttons, and it never fetches. It stays offline unless you turn on the setting that checks GitHub for new commits, which needs the [GitHub CLI](https://cli.github.com).

**Wyskr is at a very early stage.** You can add your projects, see the Git status of each one, and start and stop their servers, but there's nothing to download yet. You can follow the work in [Issues](https://github.com/alisalemx/wyskr/issues).

## Build it

You need macOS 26 or later, Xcode 26 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen
open Wyskr.xcodeproj
```

Then press Run in Xcode. You don't need an Apple developer account.

## Licence

The code is under the [MIT licence](LICENSE). The Wyskr name and icon and the Fluffy Pixel logo aren't part of it, so please give your own version a different name and icon, and leave the logo out.

Made by [Fluffy Pixel](https://fluffypixel.ca).
