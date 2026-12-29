#!/bin/bash
# Checks films in a cloud service's folder (decision D88), with a pretend one: a small disk image
# where "Google Drive" would keep its files, marked as not being on this Mac. The service is closed
# and opened again while a film plays, and the files' last-read times show that Tunnel reads no film
# by itself. In a corner of the screen; about a minute and a half.
#   scripts/check-cloud.sh
# Needs scripts/fetch-open-films.sh and scripts/make-library-clips.sh, an unlocked screen, and to
# run outside a sandbox. Nothing leaves this Mac, and no real cloud folder is looked at, unless
# TUNNEL_CLOUD_REAL names one: a folder in a real service's folder holding a film that isn't on this
# Mac. That one is then added, played and jumped in, and nothing in it is changed.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/check-app
work=$(cd "$(mktemp -d)" && pwd -P) log=$PWD/build/check-app/cloud
mount="$work/cloud/GoogleDrive-anna@example.com/My Drive"
clean() { hdiutil detach -force "$mount" > /dev/null 2>&1 || true; rm -rf "$work"; }
trap clean EXIT
mkdir -p "$mount" "$work/cloud/GoogleDrive-anna@example.com/.Encrypted" "$work/a" "$work/Local"
cat > "$work/service" <<END
#!/bin/bash
if [[ \$1 == close ]]; then hdiutil detach -force "$mount"; rmdir "$mount"
else mkdir -p "$mount"; hdiutil attach -nobrowse -noverify -mountpoint "$mount" "$work/drive.sparseimage"; fi
END
chmod +x "$work/service"
hdiutil create -size 400m -type SPARSE -fs APFS -volname Pretend "$work/drive.sparseimage" > /dev/null
"$work/service" open > /dev/null
mkdir "$mount/Films"
cp testdata/library/Films/* "testdata/open-films/Tears of Steel (2012).mp4" "$mount/Films/"
# One film with only a poster, and a show whose only artwork is the show's own.
cp "testdata/library/Films/Saltwater (2019).mkv" "$mount/Films/Paper Boats (2022).mkv"
cp "testdata/library/Films/The Quiet Orchard (2026)-poster.jpg" "$mount/Films/Paper Boats (2022)-poster.jpg"
mkdir -p "$mount/Films/Harbour Lights/Season 1"
cp "testdata/library/Films/The Quiet Orchard (2026)-fanart.jpg" "$mount/Films/Harbour Lights/fanart.jpg"
for number in 1 2; do ffmpeg -v error -i "testdata/library/Films/Saltwater (2019).mkv" -c copy -t $((5 + number)) "$mount/Films/Harbour Lights/Season 1/Harbour Lights S01E0$number.mkv"; done
cp "testdata/open-films/Caminandes S01E02 Gran Dillama.mp4" "$work/Local/Llama (2013).mp4"
ffmpeg -v error -i "testdata/library/Films/Saltwater (2019).mkv" -c copy -t 8 "$mount/Late Arrival (2021) 1080p.mkv"
find "$mount" -type f -not -path '*/.*' -exec xattr -w app.tunnel.pretend-away 1 {} \; -exec touch -m -t 202001010000 {} \; -exec touch -a -t 201901010000 {} \;
ditto build/Tunnel.app "$work/a/Tunnel.app"
[[ -z "${TUNNEL_FRESH:-}" ]] || cp app/.build/release/Tunnel "$work/a/Tunnel.app/Contents/MacOS/Tunnel" # (just built, not yet packed)
ln -s "$PWD/testdata" "$work/testdata"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.check4" "$work/a/Tunnel.app/Contents/Info.plist"
codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$work/a/Tunnel.app" 2> /dev/null
code=0
if [[ -n "${TUNNEL_CLOUD_REAL:-}" ]]; then # only a real cloud folder, named by whoever runs this
  TUNNEL_CLOUD_REAL="$TUNNEL_CLOUD_REAL" TUNNEL_TEST_SPACE=cloud TUNNEL_SELFTEST=library TUNNEL_PROBE=cloud TUNNEL_TEST_VOLUME0=1 TUNNEL_TRACE=$log-real.trace \
    TUNNEL_SLOT=${TUNNEL_SLOT:-0} perl -e 'alarm 400; exec @ARGV' "$work/a/Tunnel.app/Contents/MacOS/Tunnel" > "$log-real.txt" 2>&1 || code=$?
  grep 'self-test' "$log-real.txt"; exit $code
fi
TUNNEL_CLOUD="$work/cloud" TUNNEL_CLOUD_SERVICE="$work/service" TUNNEL_TEST_SPACE=cloud TUNNEL_SELFTEST=library TUNNEL_PROBE=cloud TUNNEL_TEST_VOLUME0=1 TUNNEL_TRACE=$log.trace \
  TUNNEL_SLOT=${TUNNEL_SLOT:-0} perl -e 'alarm 180; exec @ARGV' "$work/a/Tunnel.app/Contents/MacOS/Tunnel" > "$log.txt" 2>&1 || code=$?
passed=$(grep -c 'self-test PASS' "$log.txt" || true) failed=$(grep -c 'self-test FAIL' "$log.txt" || true)
if (( code == 0 && failed == 0 && passed > 0 )); then printf 'PASS  %-34s %s checks\n' cloud "$passed"; else
  printf 'FAIL  %-34s %s passed, %s failed, ended with %s\n' cloud "$passed" "$failed" "$code"
  grep -E 'FAIL|Fatal|crash' "$log.txt" | head -12 | cut -c1-260 | sed 's/^/      /' || true
  exit 1
fi
