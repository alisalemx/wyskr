# Wyskr

Wyskr is a Mac app that shows the Git status of your projects and which dev servers are running, and lets you start and stop those servers. You can use it from the menu bar or in a full window.

Wyskr only reads Git. It has no commit, pull, or push buttons, and it never fetches.

**Wyskr is at a very early stage.** You can add your projects and see them in a list, but it doesn't show their Git status or servers yet, and there's nothing to download. You can follow the work in [Issues](https://github.com/alisalemx/wyskr/issues).

## Build it

You need macOS 26 or later, Xcode 26 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen
open Wyskr.xcodeproj
```

Then press Run in Xcode. You don't need an Apple developer account.

## Licence

The code is under the [MIT licence](LICENSE). The Wyskr name and icon aren't part of it, so please give your own version a different name and icon.

Made by [Fluffy Pixel](https://fluffypixel.ca).
