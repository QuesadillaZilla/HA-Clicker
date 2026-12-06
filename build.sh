#!/bin/sh
# Builds "build/TV Remote.app" with swiftc (full Xcode not required).
set -eu
cd "$(dirname "$0")"
app="build/TV Remote.app"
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

swiftc "$@" -O -parse-as-library -swift-version 5 -target "$(uname -m)-apple-macos14.0" \
    Sources/TVRemote/*.swift -o "$app/Contents/MacOS/TVRemote"
cp Resources/Info.plist "$app/Contents/"
codesign --force --sign - "$app"
echo "Built $app"
