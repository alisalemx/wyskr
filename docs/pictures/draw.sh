#!/bin/bash
# Draws the README's pictures from the app's own views, with made-up projects. It never opens a window you can see.
# Usage: docs/pictures/draw.sh
set -euo pipefail
cd "$(dirname "$0")"
pictures=$PWD

for port in 4321 5173 8787; do
    if lsof -nP -iTCP:$port -sTCP:LISTEN >/dev/null; then
        echo "Port $port is in use, and the made-up servers need it." >&2
        exit 1
    fi
done

# Everything made up lives in a home folder of its own, so no real name, path, or setting can get into a picture.
home=$pictures/build/home
rm -rf "$home"
projects=$home/Projects
remotes=$home/remotes
mkdir -p "$projects" "$remotes"

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Example GIT_AUTHOR_EMAIL=example@example.com
export GIT_COMMITTER_NAME=Example GIT_COMMITTER_EMAIL=example@example.com

commit() { # project, number of commits
    for ((n = 0; n < $2; n++)); do git -C "$1" commit -q --allow-empty -m "Work"; done
}

# name, branch, uncommitted changes, commits to push, commits to pull, minutes since the last fetch
project() {
    local folder=$projects/$1 branch=$2 changes=$3 ahead=$4 behind=$5 fetched=$6
    git init -q -b "$branch" "$folder"
    printf 'node_modules/\npackage.json\n' >"$folder/.gitignore"
    git -C "$folder" add .gitignore
    commit "$folder" 1
    if [[ $fetched != never ]]; then
        git init -q --bare "$remotes/$1.git"
        git -C "$folder" remote add origin "$remotes/$1.git"
        commit "$folder" "$behind"
        git -C "$folder" push -q -u origin "$branch"
        git -C "$folder" fetch -q
        git -C "$folder" reset -q --hard "HEAD~$behind"
        commit "$folder" "$ahead"
        touch -t "$(date -v-"$fetched"M +%Y%m%d%H%M.%S)" "$folder/.git/FETCH_HEAD"
    fi
    for ((n = 0; n < changes; n++)); do echo "$n" >"$folder/draft-$n.md"; done
}

# folder, command, port, what it prints
server() {
    local folder=$projects/$1 tool=${2%% *}
    mkdir -p "$folder/node_modules/.bin"
    printf '{ "name": "%s", "version": "0.1.0", "scripts": { "dev": "%s" } }\n' "${1##*/}" "$2" >"$folder/package.json"
    printf '#!/usr/bin/env node\nconsole.log(`%s`)\nrequire("http").createServer().listen(%s, "127.0.0.1")\n' \
        "${4:-}" "$3" >"$folder/node_modules/.bin/$tool"
    chmod +x "$folder/node_modules/.bin/$tool"
}

project driftwood main 0 0 0 4
server driftwood/api "wrangler dev" 8787 "⎔ Starting local server...
[wrangler:info] Ready on http://localhost:8787
[wrangler:info] GET /tides 200 OK (12ms)
[wrangler:info] GET /tides/today 200 OK (4ms)
[wrangler:info] POST /finds 201 Created (9ms)
[wrangler:info] GET /finds 200 OK (3ms)"
server driftwood/web vite 5173
project night-market checkout-flow 3 2 0 12
server night-market "astro dev" 4321
project field-notes main 0 0 0 38
server field-notes vite 5173
project harbour-map main 0 0 4 26
server harbour-map vite 5173
project paper-kites sketches 1 0 0 never
project pocket-synth main 0 0 0 9
server pocket-synth vite 5173
project tide-table main 0 0 0 65

xcodegen --quiet
xcodebuild -project Pictures.xcodeproj -scheme Pictures -derivedDataPath build -quiet build

HOME=$home CFFIXED_USER_HOME=$home npm_config_update_notifier=false \
    build/Build/Products/Debug/Pictures.app/Contents/MacOS/Pictures "$projects" "${1:-$pictures}" "${@:2}"
