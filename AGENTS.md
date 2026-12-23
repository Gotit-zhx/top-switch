# TopSwitch — Agent Engineering Guide

macOS 13.0+ menu-bar scroll switcher for Spaces and native `⌘Tab` app switching. Zero third-party dependencies. Bundle ID: `com.topswitch.app`.

## 1. Module Boundaries

- **`TopSwitchCore`** (`Sources/TopSwitchCore/`): Pure domain logic, hot-path scroll recognizer, `EventTapService` + `TapRuntimeContext` + `AppSwitchSessionCoordinator`, `SpaceSwitcher`/`SkyLightHotKeyBridge`, `NativeAppSwitcher`, `TopSwitchSettings`, `L10n`, and `TopSwitchLog`. No SwiftUI, no AppKit window/UI ownership.
- **`TopSwitchApp`** (`Sources/TopSwitchApp/`): `@MainActor` AppKit/SwiftUI composition root (`AppDelegate`), `StatusMenuController`, `SettingsWindowController` + panes, `PermissionOnboardingController`, `LaunchAtLoginManager`, `GlobalHotKeyMonitor`, and `AppSystemPorts`.
- **`TopSwitch`** (`Sources/TopSwitch/main.swift`): Thin executable entry point calling `TopSwitchApplication.run()`.
- Preserve UserDefaults keys/migrations, bundle ID, `Resources/Info.plist` version/build, and macOS 13.0+ compatibility.

## 2. Strict Concurrency, Locks & Hot-Path Rules

- `StrictConcurrency` is enabled on all production and test targets (`Package.swift`); maintain **zero** Swift compiler warnings.
- **Locks**: Use `os.OSAllocatedUnfairLock` exclusively. Raw `os_unfair_lock_s()` is forbidden across all production targets (`scripts/lint_hot_path.sh` enforces this).
- **Hot Path (`MenuBarGeometry`, `ScrollGestureRecognizer`, `ScrollFrame`, `EventTapService`, `TapRuntimeContext`)**:
  - Zero heap allocations per scroll frame in `ScrollGestureRecognizer.process`.
  - Never call `DispatchQueue.main.sync`, `Thread.sleep`, `usleep`, or `sleep` anywhere in `TopSwitchCore`.
  - Never call `NSLog`, `print`, `UserDefaults.standard`, `CGWindowListCopyWindowInfo`, or `NSLock` on the hot path.
- **Concurrency & Logging**:
  - Isolate UI/AppKit controllers with `@MainActor`.
  - Run blocking OS/WindowServer queries on explicit background executors (`Task.detached` / dedicated serial `DispatchQueue`), never zero-`await` `async` functions on the main actor.
  - Use `TopSwitchLog` (`os.Logger`, subsystem `com.topswitch.app`) only on off-hot-path lifecycle/error boundaries.
  - Keep debug-only flags (`--preview-welcome`, `--slow-motion`) strictly inside `#if DEBUG`.

## 3. Dependency Injection & Testing

- All unit and UI tests live in Swift Testing `.testTarget`s: `Tests/TopSwitchCoreTests` and `Tests/TopSwitchAppTests` (plus standalone `Tests/Install/InstalledLaunch.swift` for disposable CI runners).
- Mock OS boundaries via protocol ports (`EventTapSystemPort`, `SkyLightBridging`, `SpaceSwitching`, `AppSwitching`, `EventTapControlling`, `LoginServiceProviding`, `HotKeyRegistering`, `AppSystemPorts`).
- **Never** reintroduce `sed` source rewriting or `cat >>` probe concatenation test harnesses.
- Offscreen test `NSWindow` instances must set `isReleasedWhenClosed = false` before calling `.close()`.

## 4. UI, Design System & Localization

- **Design System**: Use `DesignTokens` (spacing, row metrics, radii, animations, opacities, window bounds, `BrandPalette`) and `@Environment(\.interfaceDisplay)` (`highContrast`, `reduceTransparency`, `reduceMotion`).
- **Window Management**: Wrap `SettingsWindow` in `SettingsWindowController: NSWindowController`; measure SwiftUI `.formStyle(.grouped)` content height via `SettingsContentBoundsPreferenceKey` + `SettingsHeightObserver` (never traverse private AppKit `NSScrollView` trees or call `sizeThatFits` with `.greatestFiniteMagnitude`). Coalesce fits on `RunLoop.main.perform(inModes: [.common])`. Keep a single `$appLanguage` subscription in `AppDelegate`.
- **Accessibility**: Attach explicit `accessibilityIdentifier`s to interactive controls and verify localized labels/values in `AccessibilityTests`.
- **Localization**: Canonical Chinese locale is `zh-Hans` (never `zh_CN` in `Info.plist` or `.lproj`). Always format localized strings with `L10n.format(_:_:)` and maintain 100% key and format-specifier parity between `en.lproj` and `zh-Hans.lproj` (verified by `LocalizationTests`).
- **Icon Palette SSOT**: Keep `DesignTokens.BrandPalette` (`WelcomeArtworkView`) and `scripts/generate_icon.swift` color stops/alphas 100% identical; avoid force unwraps (`!`, `as!`, `try!`).

## 5. Verification Commands

Run all checks before declaring completion:

```bash
make lint-hot-path    # Static hot-path, lock-safety, and #if DEBUG zero-leak lint
make lint             # xcrun swift-format lint --strict across Sources & Tests
make test             # lint-hot-path + TopSwitchCoreTests + TopSwitchAppTests
make test-experience  # TopSwitchAppSuite (UI, accessibility, menu, lifecycle)
make test-endurance   # Release 120 Hz multi-hour recognizer replay
make bench-core       # -O WMO microbenchmark for fast-reject & recognizer
make build            # Release .app bundle, ICNS/Assets.car, codesign --verify
```

## 6. Sister-Repo (`dock-flip`) Sync Checklist

When changing shared engineering standards, keep `dock-flip` aligned on:
- `.swift-format` rules and `make lint` / `make lint-hot-path` gates.
- `DesignTokens` spacing/window/animation conventions and `InterfaceDisplay` accessibility handling.
- `OSAllocatedUnfairLock` + `StrictConcurrency` zero-warning baseline and `os.Logger` category layout.
- Release/build shell hygiene (`#!/usr/bin/env bash`, `BASH_SOURCE[0]` root resolution, dynamic `LSMinimumSystemVersion`, `ditto`, non-`--deep` signing, semver validation, safe `cleanup` traps).
- **Release Policy**: Always release via **GitHub Actions** (`release.yml` on `vX.Y.Z` tags → persistent signing + `Assets.car` → GitHub Release → `Gotit-zhx/homebrew-tap` → `brew upgrade --cask`) by default. Only build or package locally when the user explicitly requests a local build (`scripts/build_app.sh` auto-loads `~/.config/macos-plugins/signing.env`, falling back to `~/.config/topswitch/signing.env`).
