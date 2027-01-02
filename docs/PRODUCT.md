# Wyskr

## Who it's for

People who work on several coding projects on one Mac and want to see where each one stands, and which dev servers are running, without opening a terminal for each.

## In scope

The first version is a public release, downloaded from outside the Mac App Store, for macOS 26 and later. It includes:

- Adding projects in one way, where Wyskr works out what each picked folder is (December 26, 2026)
  - **A project** is added by itself. It uses Git or has a `package.json`.
  - **A folder that holds Git projects** adds all of them, and new ones show up by themselves. Wyskr looks up to three folders down, and watches each folder that has a Git project directly in it.
    - It never looks inside a project, so copies and dependencies stay out of the list. A project without Git has to be picked itself, for the same reason.
    - A new Git project shows up only directly inside a watched folder. For one in a new group of folders, add the folder again.
  - **A project with other Git projects inside** adds only the outer one, then offers the rest. Submodules and worktrees alone don't bring up the offer, because they belong to that project.
  - **A folder with no projects** isn't added, but the person can add it anyway, for a project that uses neither Git nor a `package.json`.
  - **A folder that's already covered** isn't added twice, and several folders can be picked at once.
  - **A very big folder** is searched for up to 5 seconds or 20,000 folders. Wyskr adds what it found and says it stopped. From the home folder it skips personal folders, like Desktop and Documents, because opening them makes macOS ask for permission one after another.
  - **Dropping folders** on the window or the Dock icon does the same as picking them. Files are left out. macOS also lists Wyskr under **Open With** for a folder in Finder, because an app has to say it opens folders before the Dock lets it take one. (December 26, 2026)
  - Searching only reads the names of files and folders. It never runs anything, and never follows a link inside the picked folder.
- The Git status of each project: its branch, how many files have uncommitted changes, and how far ahead or behind its remote branch it is
  - It counts what `git status` lists, so a new folder counts once. It doesn't look for uncommitted changes inside a submodule, because that would use the submodule's own settings.
  - Every comparison with a remote shows when the project was last fetched, or says that Git has no record of it. That's the last fetch from any remote. When GitHub was checked more recently, it shows that instead.
  - It looks for changes about every five seconds while the panel or the window is showing the projects, and less often when reading is slow. macOS says which projects had a file change, and Git only reads those, because reading all of them each time was most of the work Wyskr did. (January 2, 2027)
  - It still reads every project once a minute, for a change outside a project's folder, like one to the person's own Git settings. A project on a drive in another computer is read every time, because macOS doesn't see what others change there. (January 2, 2027)
- A refresh button, for reading every project's Git status and looking for new projects and running servers right away (January 1, 2027)
  - With the GitHub setting on, it also asks GitHub for new commits, however recent the last check was. With the setting off, it stays offline.
  - A project that's already being read is read again after that, because something may have changed since that reading began.
  - There's only one refresh at a time, for the panel and the window together.
- A setting to check GitHub for new commits, which starts off (December 26, 2026)
  - It asks GitHub for the latest commit of each project's branch, all in one request, about every five minutes while the panel or the window is showing. It asks again after five minutes when it's offline or refused, and says nothing about it.
  - It can say that there are new commits, but not how many, because counting them would take a fetch.
  - It uses the sign-in that the GitHub CLI, `gh`, already has, so Wyskr has no sign-in of its own. Settings says so when `gh` is missing or signed out.
  - It only covers a branch that follows one on github.com. Other hosts, and SSH addresses with a nickname for GitHub, go by the last fetch.
- A setting to check for new versions of Wyskr, which starts off (December 27, 2026)
  - It asks GitHub for the latest release about once a day while Wyskr is open, also when no window is showing. When it gets no answer, it tries again after an hour.
  - When there's a newer version, it links to the release page. It doesn't download or install it.
  - A release that was taken off "latest" stops being offered at the next check.
  - A refresh button beside the answer asks again right away, and counts as that day's check. (January 1, 2027)
- **Check for updates…** in the menus, to ask GitHub for the latest release right away (December 27, 2026)
  - It works while the setting is off, and leaves it off. Wyskr then keeps nothing from the answer, so **Get Wyskr** doesn't stay in the menus. With the setting on, it counts as that day's check.
- Which dev servers are running
  - A server is any program that waits for connections and was started in a project's folder or one inside it. One started from somewhere else doesn't show up, because nothing ties it to the project.
  - Extra ports that tools open for their own parts, like a debugger, stay hidden when the server has a main one.
  - Tools that work in a project's folder aren't servers, even though many open a port for their own use. Wyskr leaves out AI coding agents it knows by name, like Claude Code and Codex, on any port. It also leaves out Mac apps, and helpers that an app or agent runs for itself, when macOS picked their port at random. (December 26, 2026)
  - A server that an agent or editor starts still shows, and so does an app or program built in the project itself. An agent Wyskr doesn't know by name can still show up as a server.
  - Wyskr never connects to a server to learn about it, so an address always opens as `http`, even when the server uses `https`.
  - A server started outside Wyskr goes by the name of the script that started it, like `dev:api`, when `npm`, `pnpm`, `yarn`, or `bun` ran that script in this project. A script that starts several servers is one server with several addresses. (December 26, 2026)
    - Wyskr works this out from the programs that started the server. A port, a program's name, or a similar command isn't enough, because a wrong name could make someone stop the wrong server.
    - When it isn't certain, the server goes by its program's name, like `node`. That includes one started without a script, and some scripts run from another folder, like `npm run dev -w web`.
- Starting and stopping dev servers
  - A project can have several servers, like a website and an API, and Wyskr lists each one with its own start and stop. (December 25, 2026)
  - It finds them in the `package.json` files in the project's folder and up to two folders inside it. Each script named `dev`, or starting with `dev:`, is a server, and `start` counts when there's no `dev`.
  - For a project where it finds none, the person can set a start command in the window, by picking one of the project's scripts or typing any command. There's one for each project, it runs in the project's folder, and it can be changed or removed. (December 26, 2026)
    - Wyskr doesn't guess from other script names or kinds of files, because a wrong guess would put a start button on something that isn't a server. A project with nothing to serve, like a Mac or iOS app, has no start button.
  - It runs them through the person's own login shell, because that's where tools like nvm set up their paths.
  - Wyskr can stop any dev server, including one started from a terminal, an editor, or an AI agent, so clearing a forgotten server doesn't need a terminal.
  - Servers it started keep running after Wyskr quits, unless the person turns on **Stop servers when Wyskr quits** in Settings, which starts off. (January 2, 2027)
    - The next time Wyskr opens, they're still its own, so it stops them without asking. Their output can't be shown, and the window says why.
    - When one of them closes by itself, it only leaves the list. Wyskr can't tell whether it crashed, so there's no notification.
    - One that's already stopping when the person quits still stops. If Wyskr itself crashes or is forced to quit, a server it started can close too.
  - Before stopping one it didn't start, it shows the program and its folder and asks. When it knows the script, it stops the script with everything it started, because stopping only one part could leave the rest running or bring it back. It checks that it's still the same program right before stopping it, because stopping the wrong one could lose work. It only asks the program to close and never forces it.
- A notification when a server crashes, which a click opens in the window with the server's last output (December 27, 2026)
  - It only covers servers that Wyskr started, because Wyskr can't tell why any other server closed.
  - A crash is a server that closes with an error. Wyskr says nothing when the person stops it or quits Wyskr, when it finishes without an error, or when another program asks it to close, like `kill` in a terminal.
  - It's on from the start, and macOS asks for permission the first time the person starts a server, because that's when it's clear what the notifications are for. After a no, everything else works the same, and Settings says where to change it.
- Pinning projects, so the ones a person uses most stay near the top of a long list (December 26, 2026)
  - Pins are saved in Wyskr's own settings, never in the project. A project that leaves the list and comes back is still pinned.
- Selecting several projects in the window, to pin, unpin, or remove them or stop their servers together (December 26, 2026)
  - Before stopping several servers, it shows the program and folder of each one it didn't start, in one question. When Wyskr started them all, it doesn't ask, the same as for one.
  - It can't start several at once, because each one may need its command approved first.
- A choice of how projects are grouped, by what's running, by Git status, or by watched folder, for the panel and the window together (December 27, 2026)
- A choice of browser for servers' addresses, for the whole app (December 27, 2026)
  - It starts on the Mac's default browser, and follows it when that changes.
  - When the chosen browser is no longer on the Mac, addresses open in the default one. The choice stays, so it works again once the browser is back.
  - It lists the browsers macOS knows about, except those in hidden folders and caches, which are there for automated tests.
  - Other links, like the one to a new version, always open in the default browser.
- A menu bar panel and a full window
- A right-click menu on the menu bar icon, to open Wyskr or its settings, check for updates, or quit (December 27, 2026)
- A keyboard shortcut that opens the panel from any app, which the person sets (December 27, 2026)
  - It turns down keys that macOS uses, or that another app keeps to itself. macOS doesn't say when another app shares its keys, and then a press reaches both.
- Settings for where Wyskr shows, which is the menu bar, the Dock, or both, and for opening it at login (December 26, 2026)
  - Changing where it shows, or closing the window, never quits Wyskr, so its menu bar icon and crash notifications keep working.

## Principles

- **Wyskr only reads Git and never changes a project.** It has no commit, pull, push, or fetch.
  - It reads with `git --no-optional-locks`, because a plain `git status` can rewrite a file inside the project's `.git` folder.
  - It never fetches, because fetching changes a project's Git data. How far behind a branch is comes from the last time something else fetched, so the app has to make that clear. With the GitHub setting on, Wyskr can also say that something newer is there, but it still doesn't fetch it.
  - A dev server can write files in its own project while it runs. Wyskr only starts it when the person asks.
