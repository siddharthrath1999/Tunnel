#!/bin/bash
# The one-line install (D135): brew install --cask siddharthrath1999/tap/tunnel
#
# Homebrew reads a small recipe from a project of its own, github.com/siddharthrath1999/homebrew-tap. This writes it for
# a version that's already on GitHub, with the fingerprint GitHub gives the disk image, and pushes it there.
#
#   scripts/publish-tap.sh            the latest version
#   scripts/publish-tap.sh --look     only writes it into build/homebrew-tap, and says what changed
#
# Run it after every release (docs/releasing.md). Needs gh, signed in as the project's owner.
set -euo pipefail
cd "$(dirname "$0")/.."
APP=siddharthrath1999/Tunnel TAP=siddharthrath1999/homebrew-tap OUT="$PWD/build/homebrew-tap"

tag="$(gh release view -R "$APP" --json tagName --jq .tagName)"; version="${tag#v}"
sha="$(gh release view "$tag" -R "$APP" --json assets --jq ".assets[] | select(.name == \"Tunnel-$version.dmg\") | .digest")"; sha="${sha#sha256:}"
[ "${#sha}" = 64 ] || { echo "GitHub has no fingerprint for Tunnel-$version.dmg." >&2; exit 1; }
if [ -f "build/Tunnel-$version.dmg" ] && [ "$(shasum -a 256 "build/Tunnel-$version.dmg" | cut -d' ' -f1)" != "$sha" ]; then
  echo "The disk image here isn't the one on GitHub." >&2; exit 1
fi

if git -C "$OUT" rev-parse -q --verify HEAD > /dev/null 2>&1; then git -C "$OUT" pull -q --ff-only origin main; elif [ ! -d "$OUT/.git" ]; then gh repo clone "$TAP" "$OUT" -- -q; fi
# Its commits carry the same name and address as Tunnel's own: without this, git signs them with the Mac's.
for key in user.name user.email; do git -C "$OUT" config "$key" "$(git config "$key")"; done
case "$(git -C "$OUT" config user.email)" in *@users.noreply.github.com) ;; *) echo "Tunnel's own project has no GitHub address set (git config user.email)." >&2; exit 1 ;; esac
mkdir -p "$OUT/Casks"
cat > "$OUT/Casks/tunnel.rb" <<RUBY
cask "tunnel" do
  version "$version"
  sha256 "$sha"

  url "https://github.com/$APP/releases/download/v#{version}/Tunnel-#{version}.dmg"
  name "Tunnel"
  desc "Video player and library for the films you own"
  homepage "https://tunnellabs.online/"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: :tahoe
  depends_on arch: :arm64

  app "Tunnel.app"

  zap trash: [
    "~/Library/Application Support/app.tunnel.Tunnel",
    "~/Library/Caches/app.tunnel.Tunnel",
    "~/Library/HTTPStorages/app.tunnel.Tunnel",
    "~/Library/Preferences/app.tunnel.Tunnel.plist",
    "~/Library/Saved Application State/app.tunnel.Tunnel.savedState",
  ]

  caveats <<~EOS
    The first time you open Tunnel, macOS asks before letting it run, because it
    isn't notarized by Apple. Go to System Settings > Privacy & Security and
    click Open Anyway. Every step: https://tunnellabs.online/install/
  EOS
end
RUBY
cat > "$OUT/README.md" <<'MD'
# Tunnel, with Homebrew

[Tunnel](https://github.com/siddharthrath1999/Tunnel) is a free, open-source video player for Mac, with a library that builds itself. For Apple silicon and macOS 26 or later.

```bash
brew install --cask siddharthrath1999/tap/tunnel
```

The first time, macOS asks before opening it: go to **System Settings › Privacy & Security** and click **Open Anyway**. [Every step, in pictures](https://tunnellabs.online/install/)

After that, Tunnel updates itself. To remove it: `brew uninstall --cask tunnel`.

Something wrong? [Tell us at Tunnel's own project](https://github.com/siddharthrath1999/Tunnel/issues/new/choose).
MD
ruby -c "$OUT/Casks/tunnel.rb" > /dev/null
git -C "$OUT" add -A
if git -C "$OUT" diff --cached --quiet; then echo "The recipe already has $version."; exit 0; fi
git -C "$OUT" diff --cached --stat
[ "${1:-}" != "--look" ] || exit 0
git -C "$OUT" commit -q -s -m "Tunnel $version"
git -C "$OUT" push -q origin HEAD:main
echo "Homebrew installs Tunnel $version now."
