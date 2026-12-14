# Making a release

Tunnel is signed ad hoc and not notarized: the project doesn't pay for Apple's Developer Program. macOS therefore asks once before opening it; the website's [install guide](../site/install/index.html) shows people how.

1. Set the version in `app/Info.plist`: `CFBundleShortVersionString` (0.1.0), `CFBundleVersion` (a whole number that only goes up) and `TunnelReleaseName` (for example "Beta 1", or remove it for a final release).
2. Build and check: `scripts/build-app.sh`, then the self-tests (see `docs/prototypes.md` and `app/Sources/Tunnel/App/SelfTest.swift`).
3. `scripts/make-dmg.sh` makes `build/Tunnel-<version>.dmg` and its SHA-256. It runs `hdiutil`, which needs to run outside a sandbox.
4. `scripts/pack-library-source.sh` makes `build/Tunnel-<version>-library-source.tar`: the exact source of FFmpeg and the subtitle libraries, which the LGPL asks us to offer beside the app.
5. Tag and publish on GitHub, attaching both files and their `.sha256` files:
   `gh release create v<version> --title "Tunnel <version>" --notes-file <notes> build/Tunnel-*.dmg* build/Tunnel-*-library-source.tar*`
   (add `--prerelease` for a beta).
6. Once the release is up, point everything at the new file: the website's download buttons and the version and size it mentions (`site/index.html`, `site/install/index.html`), the README, and the version shown in `.github/ISSUE_TEMPLATE/problem.yml`. Raise the `?v=` number on the website's stylesheet and script links when they change, so visitors get the new ones straight away.

The app's TMDB key comes from `TMDB_TOKEN_FILE` or `Keys and Secrets/tmdb-token.txt` beside the projects folder; it's never in the repository. A build without it simply has no TMDB switch.
