# Wyskr

Wyskr is a Mac app that shows the Git status of your projects and which dev servers are running, and lets you start and stop those servers. You can use it from the menu bar or in a full window.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/pictures/window-dark.png">
  <img src="docs/pictures/window-light.png" width="964" alt="The Wyskr window. On the left is a list of seven projects, two with servers running and five without, each with its Git status and an icon that shows whether it's synced. On the right is the open project, driftwood, which is synced, with its two running servers, their addresses, and the output of one of them.">
</picture>

Wyskr is still at an early stage, and there's no download yet, so for now you [build it yourself](#build-it). You can follow the work in [Issues](https://github.com/alisalemx/wyskr/issues).

## What it does

Add a project, or a folder that holds several, and Wyskr shows the branch each one is on, its uncommitted changes, and any commits to push or pull. A green tick means the project is synced. New Git projects in that folder show up by themselves.

The servers come from each project's `package.json`. Wyskr lists every script named `dev` or starting with `dev:`, or `start` when there's no `dev`, and gives each one a button to start or stop it. If a project's server starts another way, open the project in the window and choose **Set start command…** to pick one of its scripts or type a command. Before a server's first start, you see the command and approve it. Quitting Wyskr stops the servers it started.

A server you started outside Wyskr, like from a terminal or an editor, shows up too. You can open its address, and stop it once you confirm.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/pictures/panel-dark.png">
  <img src="docs/pictures/panel-light.png" width="424" alt="The Wyskr menu bar panel. The projects with running servers are at the top, with a stop button and an address for each server. The others are under them, most with a start button. Every project shows its branch and what there is to commit, push, or pull.">
</picture>

## What it leaves alone

Wyskr only reads Git. It has no commit, pull, or push buttons, and it never fetches, so what it says about your remote is as old as your last fetch. It shows when that was, or says that Git has no record of it.

It also stays offline unless you turn on **Check GitHub for new commits** in Settings. That uses your sign-in from the [GitHub CLI](https://cli.github.com) and tells you when a branch has commits you haven't fetched.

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
