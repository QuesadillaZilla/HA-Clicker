#!/bin/sh
# Builds build/GlassProto.app, the Liquid Glass prototype (see GlassProto.swift).
set -eu
cd "$(dirname "$0")/.."
app="build/GlassProto.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
# Same workaround as ../build.sh for a stale Command Line Tools module map.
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
swiftc "$@" -O -parse-as-library -swift-version 5 -target "$(uname -m)-apple-macos26.0" \
    Prototype/GlassProto.swift -o "$app/Contents/MacOS/GlassProto"
sed -e 's/TVRemote/GlassProto/' -e 's/local.tvremote/local.glassproto/' \
    -e 's/<string>TV Remote<\/string>/<string>Glass Proto<\/string>/' Resources/Info.plist > "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "Built $app"
