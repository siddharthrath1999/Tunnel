#!/bin/bash
# Builds Tunnel.app into build/: the Rust engine, the Swift app, then the
# bundle around them, signed ad hoc so it runs on this Mac.
#   scripts/build-app.sh            release build
#   scripts/build-app.sh --open     build, then open the app
set -euo pipefail
cd "$(dirname "$0")/.."

# (Panics name the source they come from: without the folders of the Mac that built it.)
CARGO_ENCODED_RUSTFLAGS="--remap-path-prefix=$HOME="$'\x1f'"--remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=cargo"$'\x1f'"--remap-path-prefix=$PWD=tunnel" \
  cargo build --release -p tunnel-capi
swift build -c release --package-path app --disable-keychain # (Sparkle is a public download: no password to look for)

app=build/Tunnel.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp app/.build/release/Tunnel "$app/Contents/MacOS/Tunnel"
cp app/Info.plist "$app/Contents/Info.plist"
# The app icon: an Icon Composer document, compiled the way Xcode does (layered
# Liquid Glass icon in Assets.car, plus a flat AppIcon.icns for older viewers), and Tunnel's
# amber as the app's accent colour (NSAccentColorName): selections, switches and focus rings.
xcrun actool app/Resources/AppIcon.icon app/Resources/Colours.xcassets --accent-color AccentColor --compile "$app/Contents/Resources" --platform macosx \
  --minimum-deployment-target 26.0 --app-icon AppIcon --output-partial-info-plist build/icon-partial.plist \
  --output-format human-readable-text --errors > /dev/null
printf 'APPL????' > "$app/Contents/PkgInfo"
# TMDB's logo (its terms ask for it beside the credit), and Tunnel's TMDB key when this
# Mac has one (decision D30). The key never goes into the repository: it's read from
# TMDB_TOKEN_FILE, or from the Keys and Secrets folder beside the projects folder.
cp app/Resources/TMDB.svg app/Resources/Credits.html "$app/Contents/Resources/" # Credits.html: the About window's credits
token_file="${TMDB_TOKEN_FILE:-$(cd .. && cd .. && pwd)/Keys and Secrets/tmdb-token.txt}"
if [ -r "$token_file" ]; then cp "$token_file" "$app/Contents/Resources/tmdb-token"; chmod 644 "$app/Contents/Resources/tmdb-token"; else echo "note: no TMDB key, so this build can't fetch posters from TMDB"; fi
# What's New (decision D74): the list the website's page is made from, and this version's pictures.
mkdir -p "$app/Contents/Resources/WhatsNew"
cp site/whats-new/releases.json app/Resources/WhatsNew/*.mp4 "$app/Contents/Resources/WhatsNew/"
# Sparkle, the updater (decision D46): its framework, as Sparkle signed it, and its licence.
mkdir -p "$app/Contents/Frameworks"
ditto app/.build/release/Sparkle.framework "$app/Contents/Frameworks/Sparkle.framework"
cp app/Resources/Sparkle-LICENSE.txt "$app/Contents/Resources/"
# The licences of everything built into the engine, which ask to go along with it.
licences="$app/Contents/Resources/Licences"
mkdir -p "$licences"
cp third_party/src/ffmpeg/COPYING.LGPLv2.1 "$licences/FFmpeg-LGPL-2.1.txt"
cp third_party/dav1d/COPYING "$licences/dav1d-BSD-2-Clause.txt"
cp third_party/libass/licences/*.txt "$licences/"
crates="${CARGO_HOME:-$HOME/.cargo}/registry/src"
cargo tree -e normal -p tunnel-capi --prefix none --format "{p}" | grep -v '(' | sort -u | while read -r name version; do
  # The MIT text where a crate offers a choice, else the one it has.
  for file in "$crates"/*/"$name-${version#v}"/{LICENSE-MIT*,LICENSE,LICENSE.txt,LICENSES/MIT*}; do
    [ -f "$file" ] && cp "$file" "$licences/Rust-$name.txt" && continue 2
  done
  echo "no licence found for $name $version" >&2
  exit 1
done
if grep -qaF "$HOME/" "$app/Contents/MacOS/Tunnel"; then echo "the app names this Mac's home folder" >&2; exit 1; fi
# Signed ad hoc (D31), with macOS's hardened runtime: no code slipped in through DYLD settings,
# no other app reading Tunnel's memory. app/Tunnel.entitlements says why its one exception is there.
codesign --force --options runtime --entitlements app/Tunnel.entitlements --sign - "$app" 2>&1 | grep -v "replacing existing signature" || true
echo "built $app"

if [[ "${1:-}" == "--open" ]]; then open "$app"; fi
