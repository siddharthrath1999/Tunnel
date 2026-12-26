# Making a release

Tunnel is signed ad hoc and not notarized: the project doesn't pay for Apple's Developer Program. It runs with macOS's hardened runtime all the same (`scripts/build-app.sh`, `app/Tunnel.entitlements`). macOS therefore asks once before opening it; the website's [install guide](../site/install/index.html) shows people how.

1. Set the version in `app/Info.plist`: `CFBundleShortVersionString` (0.1.0), `CFBundleVersion` (a whole number that only goes up) and `TunnelReleaseName` (for example "Beta 1", or remove it for a final release).
   Give the version its What's New (D74): its summary, stories and short lines at the top of `site/whats-new/releases.json`, then `scripts/make-whats-new.py --clips` makes the website's page and the small pictures the app carries. Do this before building, because the app packs both.
2. Build and check: `scripts/build-app.sh`, then the self-tests (see `docs/prototypes.md` and `app/Sources/Tunnel/App/SelfTest.swift`). However small the change, `scripts/check-app.sh mouse` runs on the very build that goes out: it clicks through the library as a viewer does (D78). So does `scripts/check-smooth.sh`: it counts, on the screen, the pictures that never showed (D80).
3. `scripts/make-dmg.sh` makes `build/Tunnel-<version>.dmg` and its SHA-256. It runs `hdiutil`, which needs to run outside a sandbox.
4. Add the release to the list of versions the app checks (in-app updates, D46): `swift scripts/appcast.swift build/Tunnel-<version>.dmg <build number> "<version name>" v<version> <notes.html>` signs the disk image with Tunnel's update key (Ed25519, in `Keys and Secrets/tunnel-update-key.txt` beside the projects folder, made once by `scripts/make-update-key.swift`; never in the repository), checks the signature against `SUPublicEDKey` in `app/Info.plist`, and puts the new version at the top of `site/appcast.xml`. The notes are a few lines of HTML that Sparkle's window shows. Remake the disk image and this step reruns cleanly: the old entry for that build goes. If the key is ever lost, installed copies can't take updates any more: keep a copy of the key somewhere safe.
5. `scripts/pack-library-source.sh` makes `build/Tunnel-<version>-library-source.tar`: the exact source of FFmpeg and the subtitle libraries, which the LGPL asks us to offer beside the app.
6. Tag and publish on GitHub, attaching both files and their `.sha256` files:
   `gh release create v<version> --title "Tunnel <version>" --notes-file <notes> build/Tunnel-*.dmg* build/Tunnel-*-library-source.tar*`
   (add `--prerelease` for a beta).
7. Once the release is up, point everything at the new file (and push `site/appcast.xml` with the website, so installed copies find it): the website's download buttons and the version and size it mentions (`site/index.html`, `site/install/index.html`), the README, and the version shown in `.github/ISSUE_TEMPLATE/problem.yml`. Raise the `?v=` number on the website's stylesheet and script links when they change, so visitors get the new ones straight away.

8. Publish the website at tunnellabs.online: `scripts/publish-site.sh`. The old address, `siddharthrath1999.github.io/Tunnel`, publishes itself from main, and its `appcast.xml` is the list installed copies read, so never give GitHub Pages a custom domain: that would move the list (D55).

The app's TMDB key comes from `TMDB_TOKEN_FILE` or `Keys and Secrets/tmdb-token.txt` beside the projects folder; it's never in the repository. A build without it simply has no TMDB switch.
