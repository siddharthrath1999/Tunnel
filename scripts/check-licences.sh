#!/usr/bin/env bash
# Whether everything Tunnel is built from may be in it (LEGAL.md): FFmpeg without its GPL and
# "nonfree" parts, and Rust crates under licences that let MPL-2.0 stand. Takes a second.
set -euo pipefail
cd "$(dirname "$0")/.."

built=$(strings third_party/ffmpeg/lib/libavutil.a)
grep -qx 'libavutil license: LGPL version 2.1 or later' <<< "$built" || { echo "FFmpeg isn't LGPL-2.1-or-later." >&2; exit 1; }
if grep -Eq -- '--enable-(gpl|nonfree|version3)' <<< "$built"; then echo "FFmpeg was built with parts Tunnel can't have." >&2; exit 1; fi
echo "FFmpeg: LGPL version 2.1 or later"

cargo metadata --format-version 1 --locked | python3 -c '
import json, re, sys
fine = {"MIT", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause", "ISC", "Zlib", "0BSD", "Unlicense", "Unicode-3.0", "MPL-2.0"}
def allowed(text):  # all of what stands between ANDs, and one of what stands between ORs
    text = (text or "").replace("/", " OR ")
    parts = [re.split(r"\s+OR\s+", part.strip(" ()")) for part in re.split(r"\s+AND\s+", text)]
    return all(any(one.strip(" ()") in fine for one in part) for part in parts)
crates = json.load(sys.stdin)["packages"]
wrong = [name for name in ("%s %s: %s" % (c["name"], c["version"], c["license"]) for c in crates if not allowed(c["license"]))]
if wrong: sys.exit("Look at these before they go into Tunnel:\n  " + "\n  ".join(wrong))
print("Rust: %d crates, all under licences LEGAL.md allows" % len(crates))'
