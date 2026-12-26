# TopSwitch — Agent Engineering Guide

macOS 13.0+ menu-bar scroll switcher for Spaces & native `⌘Tab` apps. Zero third-party deps · Bundle ID `com.topswitch.app` · SwiftPM 5.9+ (`StrictConcurrency`, zero warnings).

## 1. Architecture & Compatibility
- One-way targets: `TopSwitchCore` (hot-path geometry/recognizer, EventTap/session coordinator, Space/App switchers, settings, L10n, `TopSwitchLog`; no SwiftUI or window ownership) ← `TopSwitchApp` (`@MainActor` AppKit/SwiftUI lifecycle, settings panes, ports) ← `TopSwitch` (thin `main.swift`).
- Preserve `UserDefaults` keys/migrations, bundle ID, `Resources/Info.plist` metadata, and macOS 13.0+ support.

## 2. Concurrency, Locks & Hot Path
- **Locks**: `os.OSAllocatedUnfairLock` only (no raw `os_unfair_lock_s()` or hot-path `NSLock`; enforced by `lint_hot_path.sh`). Release objects with reentrant `deinit` outside locks.
- **Isolation**: UI/AppKit controllers are `@MainActor`; run blocking OS / WindowServer queries on explicit background queues or `Task.detached` (never zero-`await` `async` on main actor).
- **Hot path (`TopSwitchCore`)**:
  - Zero `DispatchQueue.main.sync`, `Thread.sleep`, `usleep`, or `sleep` anywhere in `TopSwitchCore`.
  - `ScrollGestureRecognizer.process`: **0 heap allocations** per scroll frame.
  - No `NSLog`, `print`, `UserDefaults.standard`, `CGWindowListCopyWindowInfo`, or `NSLock` on hot path; use `TopSwitchLog` (`os.Logger`) off-hot-path only.
  - Zero force unwraps (`!`, `as!`, `try!`) in production code; keep `--preview-welcome` / `--slow-motion` inside `#if DEBUG`.

## 3. Testing & DI
- **Swift Testing** (`Tests/TopSwitchCoreTests`, `Tests/TopSwitchAppTests`, plus `Tests/Install/InstalledLaunch.swift` for disposable CI); mock OS boundaries via protocol ports (no `sed`/`cat >>` harnesses).
- Serialize all AppKit/UI tests under `@Suite("TopSwitchApp", .serialized) enum TopSwitchAppSuite`.
- Use isolated `UserDefaults(suiteName:)` (cleaned via `defer`), set `isReleasedWhenClosed = false` on offscreen test `NSWindow`s before `.close()`, and never install live global event taps in tests.

## 4. UI, Design System & Localization
- Keep layout/motion/opacity/window constants & `BrandPalette` in `DesignTokens` (keep `BrandPalette` 100% synced with `scripts/generate_icon.swift`); honor `@Environment(\.interfaceDisplay)` (`highContrast`, `reduceTransparency`, `reduceMotion`).
- Wrap `SettingsWindow` in `SettingsWindowController`; measure grouped `Form` height via `SettingsContentBoundsPreferenceKey` + `SettingsHeightObserver` (no private `NSScrollView` traversal or `.greatestFiniteMagnitude`), coalesce fits on `RunLoop.main.perform(inModes: [.common])`, and keep a single `$appLanguage` subscription in `AppDelegate`.
- Attach `accessibilityIdentifier` to interactive controls (`AccessibilityTests`). Maintain 100% key and format-specifier parity across `en.lproj` and `zh-Hans.lproj` (never `zh_CN`; `LocalizationTests`), formatted via `L10n.format(_:_:)`.

## 5. Release Policy & Local Cleanup
- **GitHub Actions default**: Push `vX.Y.Z` tag → `release.yml` (shared `macOS Plugins Signing` cert + Xcode 26 `Assets.car` → GitHub Release → `Casks/topswitch.rb` → `Gotit-zhx/homebrew-tap` → `brew upgrade --cask topswitch`; refresh `pages.yml` after bot Cask bump). Build locally only on explicit user request (`~/.config/macos-plugins/signing.env`, fallback `~/.config/topswitch/signing.env`).
- **Mandatory post-release local cleanup**: After releasing or any local build/packaging, unregister local `.app`/`.previous` bundles under `build/` with `lsregister -u` and delete `build/` so macOS never keeps duplicate `TopSwitch.app` copies alongside `/Applications/TopSwitch.app`.

## 6. Verification & Sister-Repo (`dock-flip`) Sync
```bash
make lint-hot-path    # Hot-path, lock-safety & #if DEBUG boundary check
make lint             # xcrun swift-format lint --strict --parallel
make test             # lint-hot-path + Core & App Swift Testing suites
make test-experience  # TopSwitchAppSuite (UI, accessibility, menu, lifecycle)
make test-endurance   # Release 120 Hz multi-hour recognizer replay
make bench-core       # -O WMO hot-path micro-benchmark
make build            # Release .app, ICNS/Assets.car, codesign --verify
```
Keep aligned with `dock-flip`: `.swift-format`, strict `Makefile` lint, `.gitignore` (`output/`), shared `scripts/*.sh`, CI/Dependabot/security hygiene (`paths-ignore`, `concurrency`, Node 24 Actions), `.serialized` AppKit test suites, `OSAllocatedUnfairLock` / `DesignTokens` / `InterfaceDisplay` / `PreferenceKey` form sizing, and Section 5 release + cleanup policy.
