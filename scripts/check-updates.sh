#!/bin/bash
# Checks that Tunnel updates itself (decisions D46 and D73), about half a minute: a pretend version 9.9,
# made from build/Tunnel.app and signed with Tunnel's update key, on a list that only this Mac serves.
# Test copies with settings of their own have to ask, download it, say "Relaunch to update" and
# become it; only mention it; download it after a yes that comes while a slow list is still being read, or
# once it's mentioned; or, after a no, do nothing. Needs scripts/make-demo-library.sh, the update key, an unlocked
# screen, and to run outside a sandbox. TUNNEL_APP=<Tunnel.app> checks another build.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d) port=11987 logs=build/check-app app=${TUNNEL_APP:-build/Tunnel.app} server=
trap 'kill "$server" 2> /dev/null || true; cp "$work/served.log" "$logs/updates-served.txt" 2> /dev/null || true; rm -rf "$work"' EXIT
if [[ "$(ioreg -n Root -d1 -a | plutil -extract IOConsoleUsers.0.CGSSessionScreenIsLocked raw - 2> /dev/null)" == true ]]; then
  echo "The screen is locked: unlock the Mac first."; exit 2
fi
[[ -d testdata/demo ]] || { echo "No testdata/demo: run scripts/make-demo-library.sh first."; exit 2; }
grep -q 'the list is still being read' "$app/Contents/MacOS/Tunnel" || { echo "$app is from before this test: run scripts/build-app.sh first."; exit 2; }
mkdir -p "$logs" "$work/served" "$work/new"
rm -f "$logs"/updates-*
plist() { /usr/libexec/PlistBuddy -c "$2" "$1/Contents/Info.plist"; }
copy() { # folder, number: a copy with settings of its own
  mkdir -p "$1"; ditto "$app" "$1/Tunnel.app"
  plist "$1/Tunnel.app" "Set :CFBundleIdentifier app.tunnel.Tunnel.update$2"
}
sign() { codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$1/Tunnel.app" 2> /dev/null; }
# The pretend version, for the copy that becomes it.
copy "$work/new" 1
plist "$work/new/Tunnel.app" "Set :CFBundleShortVersionString 9.9"
plist "$work/new/Tunnel.app" "Set :CFBundleVersion 999"
# (Opened again after the update, it's outside the test. So it isn't Tunnel at all: it only notes that it was opened.)
cat > "$work/standin.c" <<'C'
#include <mach-o/dyld.h>
#include <stdio.h>
#include <string.h>
int main(void) {
  char path[4096]; uint32_t size = sizeof path;
  if (_NSGetExecutablePath(path, &size)) return 1;
  char *app = strstr(path, "/Tunnel.app/");
  if (!app) return 1;
  strcpy(app, "/reopened.txt");
  FILE *note = fopen(path, "w");
  return note ? fclose(note) : 1;
}
C
cc -arch arm64 -mmacosx-version-min=26.0 -o "$work/new/Tunnel.app/Contents/MacOS/Tunnel" "$work/standin.c"
sign "$work/new"
hdiutil create -quiet -srcfolder "$work/new" -volname "Tunnel 9.9" -format UDZO "$work/served/Tunnel-9.9.dmg"
echo "<p>A pretend version, for a test.</p>" > "$work/notes.html"
APPCAST_FILE="$work/served/appcast.xml" APPCAST_URL="http://127.0.0.1:$port/Tunnel-9.9.dmg" \
  swift scripts/appcast.swift "$work/served/Tunnel-9.9.dmg" 999 9.9 v9.9 "$work/notes.html" > /dev/null
cat > "$work/serve.py" <<'PY'
import functools, http.server, sys, time
class Served(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith("/slow/"): # the same list, from a slow website
            time.sleep(6)
            self.path = self.path.removeprefix("/slow")
        super().do_GET()
http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), functools.partial(Served, directory=sys.argv[2])).serve_forever()
PY
python3 "$work/serve.py" "$port" "$work/served" > "$work/served.log" 2>&1 & server=$!
disown
run() { # name, number, what TUNNEL_UPDATES says, looking for updates before (true or false), looked just now
  local at="$work/$1"
  local log="$logs/updates-$1.txt" id="app.tunnel.Tunnel.update$2" code=0 passed failed list=
  [[ $1 != slow ]] || list=slow/
  copy "$at" "$2"; sign "$at"
  defaults delete "$id" 2> /dev/null || true
  defaults write "$id" SUEnableAutomaticChecks -bool "$4"
  [[ "$5" != yes ]] || defaults write "$id" SULastCheckTime -date "$(date -u '+%Y-%m-%d %H:%M:%S +0000')"
  TUNNEL_SELFTEST=library-demo TUNNEL_DEMO="$PWD/testdata/demo" TUNNEL_PROBE=updates TUNNEL_UPDATES=$3 TUNNEL_TEST_VOLUME0=1 TUNNEL_TEST_SPACE=update$2 TUNNEL_UPDATE_STANDIN=1 \
    TUNNEL_UPDATE_FEED="http://127.0.0.1:$port/${list}appcast.xml" perl -e 'alarm 75; exec @ARGV' "$at/Tunnel.app/Contents/MacOS/Tunnel" > "$log" 2>&1 || code=$?
  passed=$(grep -c 'self-test PASS' "$log" || true) failed=$(grep -c 'self-test FAIL' "$log" || true)
  if [[ $1 == downloads || $1 == slow || $1 == late ]]; then # the new version takes its place a moment after it quits
    local version try
    for try in $(seq 40); do
      version=$(plist "$at/Tunnel.app" "Print :CFBundleShortVersionString" 2> /dev/null || true)
      [[ $version == 9.9 && ( $1 != downloads || -f "$at/reopened.txt" ) ]] && break
      perl -e 'select(undef,undef,undef,0.5)'
    done
    if [[ $version == 9.9 ]] && codesign --verify --deep --strict "$at/Tunnel.app" 2> /dev/null; then passed=$((passed + 1)); else failed=$((failed + 1)); echo "self-test FAIL: it's still $version" >> "$log"; fi
    if [[ $1 != downloads ]]; then : # (it only quit)
    elif [[ -f "$at/reopened.txt" ]]; then passed=$((passed + 1)); else failed=$((failed + 1)); echo "self-test FAIL: the new version wasn't opened" >> "$log"; fi
  fi
  if (( code == 0 && failed == 0 && passed > 0 )); then printf 'PASS  updates-%-24s %s checks\n' "$1" "$passed"
  else printf 'FAIL  updates-%-24s %s passed, %s failed, ended with %s\n' "$1" "$passed" "$failed" "$code"; grep -E 'FAIL|Fatal|crash' "$log" | head -8 | sed 's/^/      /'; fi
  defaults delete "$id" 2> /dev/null || true
  defaults delete "app.tunnel.Tunnel.tests-update$2" 2> /dev/null || true
  rm -f "${TMPDIR:-/tmp/}tunnel-library-tests-update$2.sqlite"*
  rm -rf "$HOME/Library/Caches/app.tunnel.Tunnel/Pictures (tests-update$2)"
}
# At the same time, each with a library and settings of its own.
run downloads 1 "" true yes & one=$!
run looks 2 look true no & two=$!
run declined 3 no false no & three=$!
run slow 4 slow true no & four=$!
run late 5 late true no & five=$!
wait "$one" "$two" "$three" "$four" "$five"
grep -q 'GET /Tunnel-9.9.dmg' "$work/served.log" && [[ $(grep -c 'GET /Tunnel-9.9.dmg' "$work/served.log") == 3 ]] \
  && echo "PASS  only the three copies that may download did" || echo "FAIL  the new version was fetched $(grep -c 'GET /Tunnel-9.9.dmg' "$work/served.log") times"
