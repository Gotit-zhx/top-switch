# Security & Privacy

[Overview](../README.md) · [简体中文](zh-Hans/SECURITY.md) · [Docs Index](README.md) · [User Guide](GUIDE.md) · [FAQ](FAQ.md) · [Homebrew & SHA-256](HOMEBREW.md)

## Core Commitments

TopSwitch runs **100% locally on your Mac**:

- **Zero networking**: Never connects to remote servers, sends analytics, or uploads crash reports.
- **No history logging**: Never records keystrokes, scroll trails, screen pixels, or app usage history.
- **User-initiated links only**: Opens external pages in your default browser only when you explicitly click links under **Settings → About**.

---

## Why Accessibility Permission Is Required & How to Revoke It

macOS requires **Accessibility** permission so TopSwitch can recognize scroll gestures along the menu bar and trigger Space switching or the native `⌘Tab` app switcher. Without permission, TopSwitch shows only the welcome onboarding window and quits if closed.

- **During onboarding**: After clicking **Allow in System Settings**, TopSwitch reads only the System Settings window's frame and z-order to position the guide card alongside it—never capturing pixels—and stops tracking immediately once the card closes or access is granted.
- **Revoking access anytime**: Open **System Settings → Privacy & Security → Accessibility** (**Device Control and Data Access** on macOS 27+) and turn off **TopSwitch**. TopSwitch immediately stops event monitoring, closes Settings, hides its status icon, and disables its global shortcut.

---

## Exact Event & API Scope

| Feature / State | Information Processed by TopSwitch |
| --- | --- |
| Menu bar scroll switching enabled | Reads scroll location, deltas, gesture phase, modifiers, and event source across HID and login-session taps. Compares recent events strictly in memory to deduplicate forwarded smooth-scroll traffic and enforce window-origin Scroll Guard. |
| Active native `⌘Tab` switcher session | Temporarily listens to modifier changes, keys, and left clicks only while the switcher overlay is open to step, confirm, or cancel; removes session monitoring as soon as it ends. |
| Recording Settings shortcut | Receives key/mouse events inside TopSwitch only while recording; stops immediately when finished. |
| Menu bar menu | Uses native `NSMenu` handled by macOS; installs no extra outside-click monitors. |
| Frontmost app change (App Exceptions) | Checks only the active app's name and bundle ID to pause/resume switching and update the menu; keeps no usage log. |
| Gesture Preview in Sensitivity | Simulates gestures locally inside the preview pad without posting system switch events. |
| **Copy Diagnostic Summary** | Writes only app version, tap status, switching options, and exception count to the pasteboard; never reads existing clipboard content or uploads anything. |
| Paused, excluded app active, or both switches off | Immediately stops scroll-switch event taps and cancels any in-flight selection (enabled Settings hotkey remains available). Choose **Quit TopSwitch** to exit completely. |

> While the `⌘Tab` switcher is open, ordinary letter keys like `W` or `S` cancel the switcher and pass through normally; `Q` (quit) and `H` (hide) inside the switcher are built-in macOS behavior.

---

## Local-Only Data Storage

All state stays strictly on your Mac:

- **Preferences** (`~/Library/Preferences/com.topswitch.app.plist`): Scroll directions, trackpad threshold, wheel cooldown, shortcuts, icon visibility, interface language, and last selected Settings tab (Sensitivity undo history exists in memory only while the window is open).
- **App Exceptions**: Stores only your list mode plus the app names and bundle identifiers you explicitly add—no file paths or usage history.
- **Timed Pause**: Stores only an expiration timestamp so pause state survives sleep or relaunch; cleared immediately upon expiry or early resume.
- **Reset & Login Items**: **Reset to Defaults…** clears preferences, exceptions, and timed pause without altering macOS Login Items or Accessibility permissions.

> [!NOTE]
> **System Shortcuts & Diagnostics**: **Switching Diagnostics** performs read-only per-display queries for Space index, count, and active macOS Move Left/Right Space shortcuts—never posting synthetic keys or modifying system preferences. TopSwitch never auto-enables disabled macOS shortcuts and aborts switching whenever display/Space state is uncertain.

<details>
<summary>Source Audit Map</summary>

- Onboarding & guide placement: [`PermissionOnboardingController.swift`](../Sources/TopSwitchApp/PermissionOnboardingController.swift), [`PermissionGuide.swift`](../Sources/TopSwitchApp/PermissionGuide.swift)
- Lifecycle, menu bar & About links: [`AppDelegate.swift`](../Sources/TopSwitchApp/AppDelegate.swift), [`StatusMenuController.swift`](../Sources/TopSwitchApp/StatusMenuController.swift), [`AboutView.swift`](../Sources/TopSwitchApp/AboutView.swift)
- Scroll monitoring, gesture preview & switching: [`EventTapService.swift`](../Sources/TopSwitchCore/EventTapService.swift), [`ScrollGestureRecognizer.swift`](../Sources/TopSwitchCore/ScrollGestureRecognizer.swift), [`GesturePreview.swift`](../Sources/TopSwitchApp/GesturePreview.swift), [`SpaceSwitcher.swift`](../Sources/TopSwitchCore/SpaceSwitcher.swift), [`NativeAppSwitcher.swift`](../Sources/TopSwitchCore/NativeAppSwitcher.swift), [`SwitchingChecks.swift`](../Sources/TopSwitchApp/SwitchingChecks.swift)
- Shortcuts & recording: [`Shortcuts.swift`](../Sources/TopSwitchCore/Shortcuts.swift), [`GlobalHotKeyMonitor.swift`](../Sources/TopSwitchApp/GlobalHotKeyMonitor.swift), [`ShortcutRecorderComponents.swift`](../Sources/TopSwitchApp/ShortcutRecorderComponents.swift)
- Local storage, exclusions & timed pause: [`Models.swift`](../Sources/TopSwitchCore/Models.swift), [`SettingsWindowView.swift`](../Sources/TopSwitchApp/SettingsWindowView.swift), [`AppExclusions.swift`](../Sources/TopSwitchApp/AppExclusions.swift), [`SwitchingSession.swift`](../Sources/TopSwitchApp/SwitchingSession.swift), [`LaunchAtLoginManager.swift`](../Sources/TopSwitchApp/LaunchAtLoginManager.swift)

</details>

---

## Reporting Bugs & Security Vulnerabilities

- **General bugs & feedback**: Open **Settings → About → Feedback** or use [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose). Redact personal usernames, paths, or document contents from screenshots and avoid posting raw system logs.
- **Security vulnerabilities**: **Do not report security issues in public Issues.** Please submit a private report via [GitHub Security Advisories](https://github.com/Gotit-zhx/top-switch/security/advisories/new).
