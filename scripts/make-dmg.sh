#!/bin/bash
# Packs build/Tunnel.app into a disk image for downloading: build/Tunnel-<version>.dmg,
# with its window laid out (drag Tunnel into Applications; how to open it the first
# time) and Tunnel's icon on the volume. Signed ad hoc, like the app: Tunnel isn't
# notarized by Apple, so macOS asks once before opening it (see site/install).
#
#   scripts/build-app.sh && scripts/make-dmg.sh
#
# Needs no other tools: hdiutil, SetFile (Xcode) and two Swift scripts beside this one.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP=build/Tunnel.app
[ -d "$APP" ] || { echo "No $APP: run scripts/build-app.sh first." >&2; exit 1; }
codesign --verify --deep --strict "$APP"
if [ -d /Volumes/Tunnel ]; then echo "Eject the volume called Tunnel first." >&2; exit 1; fi

plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Contents/Info.plist" 2>/dev/null || true; }
VERSION=$(plist CFBundleShortVersionString)
RELEASE=$(plist TunnelReleaseName)            # "Beta 1" makes "-beta.1"
SUFFIX=""
if [[ "$RELEASE" =~ ^Beta\ ([0-9]+)$ ]]; then SUFFIX="-beta.${BASH_REMATCH[1]}"; fi
NAME="Tunnel-$VERSION$SUFFIX"

WORK=build/dmg
rm -rf "$WORK"
mkdir -p "$WORK/staging/.background"
ditto "$APP" "$WORK/staging/Tunnel.app"
ln -s /Applications "$WORK/staging/Applications"
cp "$APP/Contents/Resources/AppIcon.icns" "$WORK/staging/.VolumeIcon.icns"
swift scripts/dmg-art.swift design/brand/tunnel-on-dark-still.svg "$WORK/background.png"
# One picture at the window's own size (see dmg-art.swift: Finder on macOS 27 sizes a background by its pixels).
sips -s format tiff "$WORK/background.png" --out "$WORK/staging/.background/background.tiff" >/dev/null

# A writable image first, to lay out the window in; then a compressed, read-only copy.
hdiutil create -quiet -srcfolder "$WORK/staging" -volname Tunnel -fs HFS+ -format UDRW -ov "$WORK/writable.dmg"
MOUNT=$(hdiutil attach -readwrite -noverify -noautoopen -nobrowse "$WORK/writable.dmg" | sed -n 's|.*\(/Volumes/.*\)$|\1|p' | tail -1)
[ -d "$MOUNT" ] || { echo "Couldn't mount the image." >&2; exit 1; }
trap '[ -n "${MOUNT:-}" ] && hdiutil detach -quiet -force "$MOUNT" 2>/dev/null; true' EXIT

swift scripts/dmg-window.swift "$MOUNT"
xcrun SetFile -a C "$MOUNT"                    # show .VolumeIcon.icns as the volume's icon
rm -rf "$MOUNT/.fseventsd" "$MOUNT/.Trashes" 2>/dev/null || true
sync
hdiutil detach -quiet "$MOUNT"
MOUNT=""

hdiutil convert -quiet "$WORK/writable.dmg" -format ULMO -ov -o "build/$NAME.dmg"
hdiutil verify -quiet "build/$NAME.dmg"
(cd build && shasum -a 256 "$NAME.dmg" > "$NAME.dmg.sha256")
rm -rf "$WORK"
echo "made build/$NAME.dmg ($(du -h "build/$NAME.dmg" | cut -f1)), sha256 $(cut -d' ' -f1 "build/$NAME.dmg.sha256")"
