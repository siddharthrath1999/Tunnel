#!/bin/bash
# Takes a picture of each drawn page, twice its size: build/round-5/look/<name>.png. Names, or all.
set -euo pipefail
cd "$(dirname "$0")/../../build/round-5"; mkdir -p look
for page in ${@:-Main A-Opened A-Films B-Home B-Opened B-Films}; do
  "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --hide-scrollbars --allow-file-access-from-files --user-data-dir="$PWD/chrome-$page" --window-size=1440,900 --force-device-scale-factor=2 --screenshot="$PWD/look/$page.png" "file://${PWD// /%20}/pages/$page.html" 2> /dev/null &
done; wait
