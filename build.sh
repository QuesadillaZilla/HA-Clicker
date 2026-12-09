#!/bin/sh
# Builds "build/HA-Clicker.app" with swiftc and the Metal compiler.
set -eu
cd "$(dirname "$0")"
app="build/HA-Clicker.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
# Some Command Line Tools installs keep a stale module.modulemap next to
# bridging.modulemap ("redefinition of module 'SwiftBridging'"). Hide it for
# this build only; nothing on the system is changed.
inc="$(xcode-select -p)/usr/include/swift"
set --
if [ -f "$inc/module.modulemap" ] && [ -f "$inc/bridging.modulemap" ]; then
    : > build/empty.modulemap
    cat > build/overlay.yaml <<YAML
{"version":0,"roots":[{"type":"directory","name":"$inc","contents":[
{"type":"file","name":"module.modulemap","external-contents":"$PWD/build/empty.modulemap"}]}]}
YAML
    set -- -vfsoverlay build/overlay.yaml -Xcc -ivfsoverlay -Xcc build/overlay.yaml
fi

# DEBUG=1 adds the testing launch arguments (--preview, --open, --show, --activate,
# --bench); without it they are left out, as in releases.
[ "${DEBUG:-}" = 1 ] && set -- "$@" -D DEBUG
# This Mac's architecture, or every one in ARCHS (release.sh builds arm64 and x86_64).
archs="${ARCHS:-$(uname -m)}"
for arch in $archs; do
    swiftc "$@" -O -parse-as-library -swift-version 6 -target "$arch-apple-macos26.0" \
        Sources/HAClicker/*.swift -o "build/HAClicker-$arch"
done
lipo -create $(for arch in $archs; do printf 'build/HAClicker-%s ' "$arch"; done) \
    -output "$app/Contents/MacOS/HAClicker"
cp Resources/Info.plist "$app/Contents/"
# Shaders (the glass light) go into the default library SwiftUI's ShaderLibrary reads.
# Needs Xcode and its Metal Toolchain: xcodebuild -downloadComponent MetalToolchain
mkdir -p "$app/Contents/Resources"
# Made by tools/make-icon.swift.
cp Resources/AppIcon.icns "$app/Contents/Resources/"
xcrun -sdk macosx metal -O -std=metal3.1 -mmacosx-version-min=26.0 \
    Sources/HAClicker/*.metal -o "$app/Contents/Resources/default.metallib"
codesign --force --sign - "$app"
echo "Built $app"
