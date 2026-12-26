# TopSwitch — Agent Engineering Guide

macOS 13.0+ menu-bar scroll switcher for Spaces and native `⌘Tab` apps. Zero third-party dependencies. Bundle ID: `com.topswitch.app`. SwiftPM 5.9+ (`StrictConcurrency` enabled on all targets; keep zero warnings).

## 1. Architecture & Boundaries
- Strict one-way targets:
  - `TopSwitchCore` — pure hot-path menu-bar geometry & scroll recognizer, `EventTapService` / `TapRuntimeContext` / `AppSwitchSessionCoordinator`, `SpaceSwitcher` / `SkyLightHotKeyBridge`, `NativeAppSwitcher`, settings, localization, logging. Never imports SwiftUI or owns AppKit windows.
  - `TopSwitchApp` — `@MainActor` AppKit/SwiftUI lifecycle (`AppDelegate`, `SettingsWindowController`, `PermissionOnboardingController`, `StatusMenuController`, `LaunchAtLoginManager`, `GlobalHotKeyMonitor`, `AppSystemPorts`) and settings panes.
  - `TopSwitch` — thin executable entry (`main.swift`) calling `TopSwitchApplication.run()`.
- Preserve existing `UserDefaults` keys/migrations, bundle ID, `Resources/Info.plist` version/build metadata, and macOS 13.0+ compatibility.

## 2. Concurrency, Locks & Hot Path
- **Locks**: Use `os.OSAllocatedUnfairLock` exclusively (raw `os_unfair_lock_s()` and hot-path `NSLock` are forbidden by `scripts/lint_hot_path.sh`). Never drop objects with reentrant `deinit` while holding an unfair lock — move them out and release after unlocking.
- **Isolation**: Mark UI/AppKit controllers `@MainActor`. Run blocking OS / WindowServer queries on explicit background queues or `Task.detached` — never zero-`await` `async` functions on the main actor.
- **Hot-path rules (`TopSwitchCore`)**:
  - Zero `DispatchQueue.main.sync`, `Thread.sleep`, `usleep`, or `sleep` anywhere in `TopSwitchCore`.
  - `ScrollGestureRecognizer.process` must perform **0 heap allocations** per scroll frame.
  - No `NSLog`, `print`, `UserDefaults.standard`, `CGWindowListCopyWindowInfo`, or `NSLock` on the hot path; use `TopSwitchLog` (`os.Logger`, subsystem `com.topswitch.app`) off-hot-path only.
  - Zero force unwraps (`!`, `as!`, `try!`) in production code; keep debug CLI flags (`--preview-welcome`, `--slow-motion`) strictly inside `#if DEBUG`.

## 3. Testing & Dependency Injection
- Use **Swift Testing** (`import Testing`, `@Suite`, `@Test`, `#expect`) in `Tests/TopSwitchCoreTests` and `Tests/TopSwitchAppTests` (plus `Tests/Install/InstalledLaunch.swift` for disposable CI runners).
- Mock OS boundaries via protocol ports (`EventTapSystemPort`, `SkyLightBridging`, `SpaceSwitching`, `AppSwitching`, `EventTapControlling`, `LoginServiceProviding`, `HotKeyRegistering`, `AppSystemPorts`). Never add `sed` source-rewriting or `cat >>` probe harnesses.
- Serialize all AppKit/UI test suites under `@Suite("TopSwitchApp", .serialized) enum TopSwitchAppSuite`.
- Isolate preferences with `UserDefaults(suiteName:)` (removed via `defer`), set `isReleasedWhenClosed = false` on offscreen test `NSWindow`s before `.close()`, and never install live global event taps in tests.

## 4. UI, Design System & Localization
- **Design System**: Keep spacing, row metrics, radii, animations, opacities, window bounds, and `BrandPalette` in `DesignTokens`; honor `@Environment(\.interfaceDisplay)` (`highContrast`, `reduceTransparency`, `reduceMotion`). Keep `DesignTokens.BrandPalette` and `scripts/generate_icon.swift` color stops/alphas 100% identical.
- **Windows & Forms**: Wrap `SettingsWindow` in `SettingsWindowController: NSWindowController`; measure grouped `Form` height via `SettingsContentBoundsPreferenceKey` + `SettingsHeightObserver` (never traverse private `NSScrollView` trees or call `sizeThatFits` with `.greatestFiniteMagnitude`). Coalesce fits on `RunLoop.main.perform(inModes: [.common])` and keep a single `$appLanguage` subscription in `AppDelegate`.
- **Accessibility & Localization**: Attach `accessibilityIdentifier` to interactive controls (verified by `AccessibilityTests`). Maintain 100% key and format-specifier parity between `en.lproj` and `zh-Hans.lproj` (use `zh-Hans`, never `zh_CN`; verified by `LocalizationTests`); format parameterized strings via `L10n.format(_:_:)`.

## 5. Release Policy & Local Artifact Cleanup
- **GitHub-first release**: Always release via **GitHub Actions** (`release.yml` on `vX.Y.Z` tag → shared persistent cert `macOS Plugins Signing` + Xcode 26 `Assets.car` → GitHub Release → `Casks/topswitch.rb` → `Gotit-zhx/homebrew-tap` → `brew upgrade --cask topswitch`; refresh `pages.yml` after bot Cask bump so site SHA-256 matches). Build/package locally only when explicitly requested (`scripts/build_app.sh` loads `~/.config/macos-plugins/signing.env`, falling back to `~/.config/topswitch/signing.env`).
- **Post-release local cleanup (mandatory)**: After every release (or local build/packaging/verification), unregister any local app bundles under `build/` via `lsregister -u` and delete `build/` (including `.app`, `.previous`, staging dirs, and `.dmg` copies) so macOS never retains duplicate copies of `TopSwitch.app` alongside `/Applications/TopSwitch.app`.

## 6. Verification & Sister-Repo (`dock-flip`) Sync
```bash
make lint-hot-path    # Static hot-path, lock-safety, and #if DEBUG zero-leak check
make lint             # xcrun swift-format lint --strict --parallel across Sources & Tests
make test             # lint-hot-path + TopSwitchCoreTests + TopSwitchAppTests
make test-experience  # TopSwitchAppSuite (UI, accessibility, menu, lifecycle)
make test-endurance   # Release 120 Hz multi-hour recognizer replay
make bench-core       # -O WMO micro-benchmark for fast-reject & recognizer
make build            # Release .app bundle, ICNS/Assets.car, codesign --verify
```
Keep aligned with `dock-flip`:
1. `.swift-format`, `Makefile` strict lint, `.gitignore` (`output/`), and shared shell scripts (`macos_sdk.sh`, `lint_hot_path.sh`, `build_app.sh`, `package_release.sh`, `update_cask.sh`).
2. GitHub workflows (`ci.yml` with `paths-ignore` + `concurrency`, Node 24 Actions, `timeout-minutes`, `dependabot.yml`, `CODE_OF_CONDUCT.md`, secret scanning).
3. Swift Testing + `.serialized` AppKit suites, `OSAllocatedUnfairLock`, `DesignTokens`, `InterfaceDisplay`, and `PreferenceKey` grouped-`Form` sizing.
4. Release policy (shared `macOS Plugins Signing` cert via GitHub Actions) and mandatory post-release local `build/` cleanup.
