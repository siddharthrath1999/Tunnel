#!/bin/bash
# Publishes the website to Cloudflare (tunnellabs.online, D55), then checks that every live file
# is ours, byte for byte. GitHub Pages publishes the same files at the old address by itself
# (.github/workflows/pages.yml), where Tunnel reads its list of versions.
#
#   scripts/publish-site.sh                 publish, then check https://tunnellabs.online
#   scripts/publish-site.sh --check         only check
#   SITE_URL=https://… scripts/publish-site.sh --check    check another address
#
# Needs Node and `npx wrangler login`, once, by whoever owns the Cloudflare account. It publishes
# what's committed and on GitHub, never half-finished work.
#
# The pictures of the library with real films' posters aren't on GitHub (D134): they're in site-films, which git leaves
# out, under the same names as the made-up ones in site, and take their place here. scripts/make-library-pictures.sh
# famous and scripts/make-demos.sh famous make them. Without that folder the website shows the made-up ones, as GitHub
# Pages does, and this script stops unless told that it's meant (MADE_UP=1).
set -euo pipefail
cd "$(dirname "$0")/.."

out="$PWD/build/site-publish"
films="$PWD/site-films"
mkdir -p "$out"
if [ ! -d "$films/assets" ] && [ -z "${MADE_UP:-}" ]; then
  echo "site-films isn't here: make it with scripts/make-library-pictures.sh famous, or say MADE_UP=1." >&2; exit 1
fi
git archive HEAD site wrangler.jsonc | tar -x -C "$out"
# Files that have left the website since the last time
(cd "$out" && find site -type f) | while read -r file; do
  git cat-file -e "HEAD:$file" 2>/dev/null || rm "$out/$file"
done
# The real films' pictures, each in the place of a made-up one: never a file that GitHub's website doesn't have.
if [ -d "$films/assets" ] && [ -z "${MADE_UP:-}" ]; then
  (cd "$films" && find assets -type f ! -name '.*') | while read -r file; do
    [ -f "$out/site/$file" ] || { echo "site-films/$file has nothing to take the place of in site." >&2; exit 1; }
    cp "$films/$file" "$out/site/$file"
  done
fi

if [ "${1:-}" != "--check" ]; then
  # (Their Download buttons come from the install guide: after a release they must be made again.)
  if ! scripts/make-whats-new.py --check > /dev/null; then
    echo "What's New is out of date: run scripts/make-whats-new.py, commit and push." >&2; exit 1
  fi
  if ! scripts/make-help.py --check > /dev/null; then
    echo "Help is out of date: run scripts/make-help.py, commit and push." >&2; exit 1
  fi
  git fetch -q origin main
  if ! git diff --quiet HEAD -- site wrangler.jsonc; then
    echo "The website has changes that aren't committed." >&2; exit 1
  fi
  if ! git diff --quiet HEAD origin/main -- site wrangler.jsonc; then
    echo "The website here isn't what's on GitHub's main: push it first." >&2; exit 1
  fi
  (cd "$out" && WRANGLER_SEND_METRICS=false npx --yes --prefer-offline wrangler deploy)
  export JUST_PUBLISHED=1
fi

url="${SITE_URL:-https://tunnellabs.online}"
same() { # one file: the page's own address for a page, as a visitor would ask for it
  path="${1#site/}"; path="${path%index.html}"
  # Asked for as Safari would: Cloudflare adds its tracking script only for real browsers.
  # Into a file, so that a try cut short by a slow connection leaves nothing behind for the next.
  # Just after publishing, Cloudflare still hands out some old files: those are asked for again for half a minute.
  live=$(mktemp)
  for try in 1 2 3 4 5 6 7; do
  if ! curl -sf --retry 3 --retry-all-errors --speed-limit 1000 --speed-time 30 -o "$live" -H "Accept: text/html,*/*" \
    -A "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15" \
    "$2/$path?check=$RANDOM"; then echo "  couldn't be fetched: $path"; rm -f "$live"; exit 1; fi
  if cmp -s "$live" "$1"; then rm -f "$live"; return 0; fi
  [ -z "${JUST_PUBLISHED:-}" ] || sleep 5
  done
  echo "  differs: $path"; rm -f "$live"; exit 1
}
export -f same
cd "$out"
# (Two files are for Cloudflare, and the third is what it shows for an address that isn't there.)
ours() { find site -type f ! -name _headers ! -name _redirects ! -name 404.html "$@"; }
lost() { curl -s "$url/nothing-here-$RANDOM/" | cmp -s - site/404.html; }
moved() { [ "$(curl -s -o /dev/null -w '%{redirect_url}' "$url/guides/nas/")" = "$url/help/nas/" ]; }
soon() { for try in 1 2 3 4 5 6; do "$1" && return 0; [ -n "${JUST_PUBLISHED:-}" ] || return 1; sleep 5; done; return 1; }
soon lost || { echo "  an address that isn't there doesn't show ours"; exit 1; }
soon moved || { echo "  the guides' old addresses don't lead to Help"; exit 1; }
ours -print0 | xargs -0 -P 8 -I{} bash -c 'same "$1" "$2"' _ {} "$url" \
  && echo "Every file at $url is ours ($(ours | wc -l | tr -d ' ') files)."
