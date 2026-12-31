#!/bin/bash
# Makes build/AirPlay Trial.app from prototype 9 (D128): opens a film, turns ten minutes of it into a stream, and sends that to
# a TV with Apple's own AirPlay button. A trial, not part of Tunnel; it needs Homebrew's ffmpeg. `--check` tries films without a
# window or a TV: prototypes/p9-airplay/.build/release/P9AirPlay --check build/airplay <films…>
set -euo pipefail
cd "$(dirname "$0")/.."
[ -x /opt/homebrew/bin/ffmpeg ] || { echo "Needs Homebrew's ffmpeg"; exit 1; }
swift build -c release --package-path prototypes/p9-airplay
app="build/AirPlay Trial.app"
mkdir -p "$app/Contents/MacOS"
cp prototypes/p9-airplay/.build/release/P9AirPlay "$app/Contents/MacOS/AirPlay Trial"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>app.tunnel.airplay-trial</string>
  <key>CFBundleName</key><string>AirPlay Trial</string>
  <key>CFBundleExecutable</key><string>AirPlay Trial</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSLocalNetworkUsageDescription</key><string>The TV fetches the film from this Mac over your own network.</string>
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PLIST
codesign --force --sign - "$app"
echo "Made $app"
