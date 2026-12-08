#!/bin/sh
# Builds a universal (Apple silicon and Intel) "TV Remote.app" and packages it as
# dist/TV-Remote-<version>.dmg for a GitHub release.
set -eu
cd "$(dirname "$0")"

# A release is built from what is committed, so the DMG matches its tag.
if [ -n "$(git status --porcelain)" ]; then
    echo "Commit or stash your changes first; a release is built from a clean tree." >&2
    exit 1
fi

# No DEBUG: the testing launch arguments are left out.
DEBUG= ARCHS="arm64 x86_64" ./build.sh
app="build/TV Remote.app"
archs=$(lipo -archs "$app/Contents/MacOS/TVRemote")
case "$archs" in
    *arm64*x86_64*|*x86_64*arm64*) ;;
    *) echo "Expected arm64 and x86_64, got: $archs" >&2; exit 1 ;;
esac
codesign --verify --strict "$app"

version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
# Release notes: this version's section of the changelog, without its heading.
notes="dist/notes-$version.md"
mkdir -p dist
awk -v v="## $version" '$0 == v { on = 1; next } on && /^## / { exit } on' CHANGELOG.md > "$notes"
if [ ! -s "$notes" ]; then
    echo "CHANGELOG.md has no \"## $version\" section." >&2
    exit 1
fi

dmg="dist/TV-Remote-$version.dmg"
stage="build/dmg"
rm -rf "$stage" "$dmg"
mkdir -p "$stage"
ditto "$app" "$stage/TV Remote.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname "TV Remote" -srcfolder "$stage" -ov -format UDZO "$dmg"
rm -rf "$stage"
echo "Built $dmg ($archs)"
shasum -a 256 "$dmg"
echo "Publish it with:"
echo "  gh release create v$version \"$dmg\" --title \"TV Remote $version\" --notes-file \"$notes\""
