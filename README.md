# Whisker

Whisker is a Mac app that shows the Git status of your projects and which dev servers are running, and lets you start and stop those servers. You can use it from the menu bar or in a full window.

Whisker only reads Git. It has no commit, pull, or push buttons, and it never fetches.

**Whisker is at a very early stage.** The app opens, but it's empty and there's nothing to download yet. You can follow the work in [Issues](https://github.com/alisalemx/whisker/issues).

## Build it

You need macOS 26 or later, Xcode 26 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen
open Whisker.xcodeproj
```

Then press Run in Xcode. You don't need an Apple developer account.

## Licence

The code is under the [MIT licence](LICENSE). The Whisker name and icon aren't part of it, so please give your own version a different name and icon.

Made by [Fluffy Pixel](https://fluffypixel.ca).
