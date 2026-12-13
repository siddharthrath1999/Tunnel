#!/bin/bash
# Builds Tunnel.app into build/: the Rust engine, the Swift app, then the
# bundle around them, signed ad hoc so it runs on this Mac.
#   scripts/build-app.sh            release build
#   scripts/build-app.sh --open     build, then open the app
set -euo pipefail
cd "$(dirname "$0")/.."

cargo build --release -p tunnel-capi
swift build -c release --package-path app

app=build/Tunnel.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp app/.build/release/Tunnel "$app/Contents/MacOS/Tunnel"
cp app/Info.plist "$app/Contents/Info.plist"
# The app icon: an Icon Composer document, compiled the way Xcode does (layered
# Liquid Glass icon in Assets.car, plus a flat AppIcon.icns for older viewers).
xcrun actool app/Resources/AppIcon.icon --compile "$app/Contents/Resources" --platform macosx \
  --minimum-deployment-target 26.0 --app-icon AppIcon --output-partial-info-plist build/icon-partial.plist \
  --output-format human-readable-text --errors > /dev/null
printf 'APPL????' > "$app/Contents/PkgInfo"
codesign --force --sign - "$app" 2>&1 | grep -v "replacing existing signature" || true
echo "built $app"

if [[ "${1:-}" == "--open" ]]; then open "$app"; fi
