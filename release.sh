#!/bin/sh
# Builds a universal (Apple silicon and Intel) "TV Remote.app" and packages it as
# dist/TV-Remote-<version>.dmg for a GitHub release.
set -eu
cd "$(dirname "$0")"
ARCHS="arm64 x86_64" ./build.sh
version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
dmg="dist/TV-Remote-$version.dmg"
stage="build/dmg"
rm -rf "$stage" "$dmg"
mkdir -p "$stage" dist
ditto "build/TV Remote.app" "$stage/TV Remote.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname "TV Remote" -srcfolder "$stage" -ov -format UDZO "$dmg"
rm -rf "$stage"
echo "Built $dmg"
shasum -a 256 "$dmg"
echo "Publish it with:"
echo "  gh release create v$version \"$dmg\" --title \"TV Remote $version\" --notes-file CHANGELOG.md"
