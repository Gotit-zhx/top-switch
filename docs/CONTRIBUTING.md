# Contributing to TopSwitch

[Overview](../README.md) · [Docs Index](README.md) · [User Guide](GUIDE.md) · [Security & Privacy](SECURITY.md) · [Homebrew & SHA-256](HOMEBREW.md) · [AGENTS.md](../AGENTS.md)

Contributions of all kinds are welcome—bug reports, documentation improvements, localization fixes, and Swift patches. Please review our [Code of Conduct](../CODE_OF_CONDUCT.md) before participating.

---

## Non-Code Contributions

- **Questions & ideas**: Use **Settings → About → Feedback** or [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose) (English or Chinese are both welcome). Include your TopSwitch version, macOS version, input device, reproduction steps, and status summary; redact personal data from screenshots.
- **Docs & localization**: PRs improving English or Simplified Chinese (`zh-Hans`) copy are always appreciated.
- **Security vulnerabilities**: Never post exploit details in public Issues—see [Security & Privacy](SECURITY.md#reporting-bugs-and-security-vulnerabilities).

---

## Local Build & Checks

TopSwitch targets **macOS 13+** (Apple Silicon & Intel) using SwiftPM 5.9+ ([`Package.swift`](../Package.swift)) with **zero third-party dependencies**. Apple Command Line Tools are sufficient to compile and test locally; official releases also use Xcode 26+ `actool` to compile the layered [`Resources/AppIcon.icon`](../Resources/AppIcon.icon/) into `Assets.car` (local CLT builds fall back cleanly to standalone ICNS icons).

Run from the repository root (no Accessibility permission required):

```bash
make test
make build
```

[`make build`](../scripts/build_app.sh) produces and verifies `build/TopSwitch.app` (using ad-hoc signing unless persistent signing env is configured).

Common targets:
- `make lint-hot-path`: Verifies hot-path, lock-safety, and `#if DEBUG` boundaries (also runs inside `make test`).
- `make lint`: Strict `xcrun swift-format lint --strict --parallel` across `Sources/` and `Tests/`.
- `make bench-core`: Optimized (`-O -whole-module-optimization`) fast-reject and recognizer micro-benchmark.
- `TOPSWITCH_UNIVERSAL=1 make build`: Builds a Universal (`arm64` + `x86_64`) bundle.
- `make run`: Builds and launches `build/TopSwitch.app`.
- `make install`: Builds and replaces `/Applications/TopSwitch.app`, then unregisters and deletes `build/TopSwitch.app`.
- `make clean`: Unregisters `build/TopSwitch.app` and removes `.build/` and `build/`.

---

## Targeted Test Suites

`make test` runs `lint-hot-path` followed by Swift Testing suites for `TopSwitchCoreTests` and `TopSwitchAppTests` (AppKit UI tests require an active macOS desktop session):

| Command | Coverage |
| --- | --- |
| `make test` | `lint-hot-path` + full [`TopSwitchCoreTests`](../Tests/TopSwitchCoreTests/) and [`TopSwitchAppTests`](../Tests/TopSwitchAppTests/) |
| `make test-experience` | Runs `TopSwitchAppSuite` (settings, accessibility, menus, permissions, exclusions via protocol DI) |
| `make test-endurance` | Release-mode `EnduranceTests` (120 Hz accelerated multi-hour replay + paced timing check; logs to `.build/experience/endurance.log`) |

Offscreen replay cannot cover live Space transitions, system permission prompts, or live menu bar compositing. Note any areas needing real-Mac verification in your PR.

---

## Architecture & PR Conventions

See [`AGENTS.md`](../AGENTS.md) for the full engineering specification. Key expectations:

- **One-way targets**: [`TopSwitchCore`](../Sources/TopSwitchCore/) (no SwiftUI or window ownership) ← [`TopSwitchApp`](../Sources/TopSwitchApp/) (`@MainActor` AppKit/SwiftUI) ← [`TopSwitch`](../Sources/TopSwitch/main.swift).
- **DI & test isolation**: Mock OS boundaries through protocol ports; never add `sed` source-rewriting or `cat >>` probe scripts. Always isolate `UserDefaults(suiteName:)`, set `isReleasedWhenClosed = false` on offscreen test windows, and nest AppKit tests under `@Suite("TopSwitchApp", .serialized) enum TopSwitchAppSuite`.
- **Concurrency & hot path**: Zero warnings under `StrictConcurrency`, `OSAllocatedUnfairLock` only, zero blocking calls in `TopSwitchCore`, and 0 heap allocations per frame in `ScrollGestureRecognizer.process`.
- **Bilingual parity**: Keep `en.lproj` and `zh-Hans.lproj` in [`Sources/TopSwitchCore/Resources/`](../Sources/TopSwitchCore/Resources/) 100% synced in keys and format specifiers.
- **CLT compatibility**: Keep SwiftUI state compatible with standalone Command Line Tools (avoid Xcode-only macros; see [`DesignComponents.swift`](../Sources/TopSwitchApp/DesignComponents.swift)).
- **Before opening a PR**: Run `make lint-hot-path`, `make lint`, `make test`, and `make build`. For user-visible changes, update `README.md`, `docs/zh-Hans/README.md`, `docs/GUIDE.md`, `docs/zh-Hans/GUIDE.md`, `docs/FAQ.md`, `docs/zh-Hans/FAQ.md`, `site/content.json`, and `docs/CHANGELOG.md` as applicable, and complete the [PR template](../.github/PULL_REQUEST_TEMPLATE.md).

---

## Maintainer Release Process

Official releases run via **GitHub Actions** by default (shared persistent signing certificate `macOS Plugins Signing` + Xcode 26 `Assets.car`):

1. Bump `CFBundleShortVersionString` and increment `CFBundleVersion` in [`Resources/Info.plist`](../Resources/Info.plist).
2. Add a `## [X.Y.Z] - YYYY-MM-DD` bilingual entry to [`docs/CHANGELOG.md`](CHANGELOG.md), update [`CITATION.cff`](../CITATION.cff) and `site/content.json`, then run `python3 scripts/build_site.py --out _site --sync-root --check`.
3. Push `main` and an annotated `vX.Y.Z` tag. [`.github/workflows/release.yml`](../.github/workflows/release.yml) runs `make test`, builds and signs the Universal `.dmg` with `TOPSWITCH_REQUIRE_GLASS=1`, verifies it with [`scripts/test_install.sh`](../scripts/test_install.sh), publishes the GitHub Release, and updates [`Casks/topswitch.rb`](../Casks/topswitch.rb).
4. Trigger/confirm `Gotit-zhx/homebrew-tap` sync and refresh `pages.yml` after the Cask bump commit so the website displays the latest SHA-256.
5. **Post-release local cleanup (mandatory)**: If any local build or packaging was run, unregister local `.app`/`.previous` bundles under `build/` with `lsregister -u` and remove `build/` so macOS never keeps duplicate copies alongside `/Applications/TopSwitch.app`.

### Optional Local Distribution Check

Full Glass icon validation requires Xcode 26+ (`actool`):

```bash
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
make release VERSION="$version"
./scripts/test_install.sh "$version"
```

[`scripts/test_install.sh`](../scripts/test_install.sh) verifies checksum, DMG integrity, architectures, icons, and localizations in an isolated temp directory (and only exercises live launch on disposable GitHub-hosted CI runners). Use [`scripts/update_cask.sh`](../scripts/update_cask.sh) only with the SHA-256 of the published release `.dmg`, then clean up `build/` when done.
