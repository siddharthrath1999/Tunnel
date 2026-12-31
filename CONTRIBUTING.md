# Contributing to Tunnel

Thank you for your interest. The most useful help is [an issue](https://github.com/siddharthrath1999/Tunnel/issues/new/choose): something that went wrong, or a file that won't play. Questions and ideas have a place of their own, [Discussions](https://github.com/siddharthrath1999/Tunnel/discussions). If you'd like to write code, open an issue first so we can talk it through. These are the rules for code.

## Ground rules

1. **No GPL or AGPL code.** Tunnel is MPL-2.0. Code under the GPL (for example from mpv, IINA, alass or Jellyfin's Intro Skipper) can't be included, even in part. Learn from it, then write your own.
2. **New dependencies need a licence check.** Allowed: MIT, Apache-2.0, BSD, ISC, Zlib, MPL-2.0, and LGPL for C libraries linked as documented in [LEGAL.md](LEGAL.md). We check this before merging.
3. **Sign off your commits** under the [Developer Certificate of Origin](https://developercertificate.org/): `git commit -s`.
4. **AI-assisted contributions are welcome**, but the person submitting is responsible for every line: they must understand it, have tested it, and be able to licence it under MPL-2.0.
5. **No video or sound files in the repository.** Test media is made by scripts or fetched from openly licensed sources into `testdata/`, which git ignores.

## Style

- Rust: `cargo fmt` and `cargo clippy` clean.
- GitHub checks every pull request that touches the code (`.github/workflows/checks.yml`): the style, the licences (`scripts/check-licences.sh`), the engine's tests, and that the app builds.
- Swift: follow the Swift API Design Guidelines.
- Keep the Rust engine free of platform UI code; Apple-specific rendering lives in the Swift layer (see [docs/architecture.md](docs/architecture.md)).

## Reporting security issues

Please don't open a public issue. See [SECURITY.md](SECURITY.md).
