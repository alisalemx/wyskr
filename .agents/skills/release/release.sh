#!/bin/bash
# Builds and checks a release of Wyskr from the current commit, and puts Wyskr.zip in build/release.
# It publishes nothing without --publish. Ask Ali before using that, because people can download it right away.
# Usage: release.sh [--publish <notes.md>]
set -euo pipefail
cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"

fail() { echo "Stopped: $1" >&2; exit 1; }

notes=
if [[ $# -gt 0 ]]; then
    [[ $# -eq 2 && $1 == --publish ]] || fail "use it alone, or with --publish <notes.md>"
    notes=$2
    [[ -s $notes ]] || fail "there are no release notes in $notes"
fi

[[ -z $(git status --porcelain) ]] || fail "commit the changes first, because a release is built from a commit"
commit=$(git rev-parse HEAD)
version=$(sed -nE 's/^ *MARKETING_VERSION: "(.*)"$/\1/p' project.yml)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "MARKETING_VERSION in project.yml isn't three numbers"
tag=v$version
# The number of commits, so it goes up with every release and nobody has to keep count.
build=$(git rev-list --count HEAD)

git fetch -q origin main
published=$(git ls-remote --tags origin "refs/tags/$tag")
[[ -z $published ]] || fail "$tag already exists, so raise MARKETING_VERSION in project.yml"
if [[ -n $notes ]]; then
    [[ $commit == "$(git rev-parse origin/main)" ]] || fail "this isn't the latest commit on GitHub's main"
fi

# A clean copy outside the home folder, so nothing uncommitted and no path with a person's name gets into the app.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/source" "$work/opened"
git archive "$commit" | tar -x -C "$work/source"

echo "Testing and building $version ($build)…"
(cd "$work/source" && xcodegen --quiet) || fail "xcodegen didn't work"
(
    swift test --package-path "$work/source/WyskrCore" || exit 1
    # In a folder of its own, because the build below runs at the same time.
    cd "$work/source" && xcodebuild -project Wyskr.xcodeproj -scheme Wyskr -derivedDataPath build-tests -quiet test
) >"$work/tests.log" 2>&1 &
tests=$!
built=yes
(
    cd "$work/source" || exit 1
    # Without the entitlement Xcode adds for debugging, which Apple refuses to notarize, and without debug symbols.
    xcodebuild -project Wyskr.xcodeproj -scheme Wyskr -configuration Release -derivedDataPath build \
        -destination 'generic/platform=macOS' -quiet \
        CURRENT_PROJECT_VERSION="$build" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
        DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES build
) >"$work/build.log" 2>&1 || built=
wait "$tests" || { tail -40 "$work/tests.log" >&2; fail "a test failed"; }
[[ -n $built ]] || { tail -40 "$work/build.log" >&2; fail "it didn't build"; }

release=$PWD/build/release
rm -rf "$release"
mkdir -p "$release"
ditto -c -k --norsrc --keepParent "$work/source/build/Build/Products/Release/Wyskr.app" "$release/Wyskr.zip"

# Everything below looks at the app that comes out of the zip, because that's the one people get.
ditto -x -k "$release/Wyskr.zip" "$work/opened"
app=$work/opened/Wyskr.app
info() { plutil -extract "$1" raw "$app/Contents/Info.plist"; }
codesign --verify --deep --strict "$app" || fail "the signature is broken"
[[ $(info CFBundleShortVersionString) == "$version" && $(info CFBundleVersion) == "$build" ]] || fail "the app has the wrong version"
[[ $(lipo -archs "$app/Contents/MacOS/Wyskr") == *x86_64*arm64* ]] || fail "it doesn't run on both kinds of Mac"
[[ $(codesign -d --entitlements - "$app" 2>/dev/null) != *get-task-allow* ]] || fail "other programs could debug the app"
! grep -rqa "/Users/" "$app" || fail "the app has a path from this Mac in it"

echo "Tests passed. Wyskr $version ($build) is in $release/Wyskr.zip"
codesign -dv "$app" 2>&1 | grep -E '^(Authority|Signature|TeamIdentifier)'
if [[ -z $notes ]]; then
    echo "Nothing was published."
    exit
fi

gh release create "$tag" "$release/Wyskr.zip" --target "$commit" --title "Wyskr $version" --notes-file "$notes"
curl -fsSL "https://github.com/alisalemx/wyskr/releases/latest/download/Wyskr.zip" -o "$work/download.zip"
cmp "$release/Wyskr.zip" "$work/download.zip" || fail "it's published, but the download isn't the file that was checked"
echo "Published. The latest download is the file that was checked."
