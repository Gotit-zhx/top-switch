# Security & Privacy

[Overview](../README.md) · [简体中文](zh-Hans/SECURITY.md) · [Docs Index](README.md) · [User Guide](GUIDE.md) · [FAQ](FAQ.md) · [Homebrew & SHA-256](HOMEBREW.md)

## Local-only operation

TopSwitch runs locally on your Mac:

- **No network requests**: Does not connect to remote servers, collect analytics, or upload crash reports.
- **No history logging**: Does not store keystrokes, scroll trails, screen images, or app usage history.
- **User-initiated links only**: Opens external URLs in your default browser only when you click links in **Settings → About**.

---

## Accessibility permission and revocation

macOS requires **Accessibility** permission so TopSwitch can recognize scroll gestures on the menu bar and trigger Space switching or the native `⌘Tab` app switcher. Without permission, TopSwitch shows only the welcome window and quits if closed.

- **During onboarding**: After clicking **Allow in System Settings**, TopSwitch reads only the System Settings window’s bounds and z-order to position the guide card alongside it. It does not capture pixels and stops tracking as soon as the card closes or access is granted.
- **Revoking permission**: Open **System Settings → Privacy & Security → Accessibility** (**Device Control and Data Access** on macOS 27+) and turn off **TopSwitch**. TopSwitch stops event monitoring, closes Settings, hides its status icon, and disables its global shortcut.

---

## Event and API scope

| Feature or state | Information processed |
| --- | --- |
| Menu bar scroll switching enabled | Reads scroll location, deltas, gesture phase, modifiers, and event source across HID and login-session taps. Compares recent events in memory only to deduplicate forwarded smooth-scroll events and enforce the window scroll guard. |
| Active native `⌘Tab` switcher session | Temporarily listens to modifier changes, keys, and left clicks only while the switcher is open to select, confirm, or cancel; removes session monitoring when the session ends. |
| Recording the Settings shortcut | Receives key and mouse events inside TopSwitch only while recording; stops immediately when finished. |
| Menu bar menu | Uses native `NSMenu` managed by macOS; installs no extra outside-click monitors. |
| Frontmost app change (App Exceptions) | Checks only the active app’s name and bundle ID to update switching state and menu items; keeps no usage log. |
| Gesture Preview in Sensitivity | Simulates gestures locally inside the preview pad without posting system switch events. |
| **Copy Diagnostic Summary** | Writes only version, monitoring state, switching options, and exception count to the pasteboard; does not read existing clipboard contents or upload data. |
| Paused, excluded app active, or both switches off | Stops scroll-switch event taps and cancels any active selection (an enabled Settings shortcut remains active). Choose **Quit TopSwitch** to exit the process. |

> While the native `⌘Tab` switcher is open, ordinary letter keys such as `W` or `S` cancel selection and pass through; pressing `Q` (quit) or `H` (hide) inside the switcher is built-in macOS behavior.

---

## Locally stored data

All stored state remains on your Mac:

- **Preferences** (`~/Library/Preferences/com.topswitch.app.plist`): Scroll directions, swipe threshold, wheel interval, shortcuts, icon visibility, interface language, and last selected Settings tab (Sensitivity undo history exists in memory only while the window is open).
- **App Exceptions**: Stores only the list mode plus the app names and bundle identifiers you add—no file paths or usage history.
- **Timed Pause**: Stores only an expiration timestamp so pause state survives sleep or relaunch; cleared on expiry or early resume.
- **Reset and Login Items**: **Reset to Defaults…** clears preferences, exceptions, and timed pause without changing macOS Login Items or Accessibility permissions.

> [!NOTE]
> **System shortcuts and diagnostics**: **Switching Diagnostics** reads per-display Space index, count, and active Move Left/Right Space shortcuts read-only without posting keys or changing system preferences. TopSwitch does not auto-enable disabled macOS shortcuts and skips switching when display or Space state cannot be confirmed.

<details>
<summary>Source audit map</summary>

- Onboarding and guide placement: [`PermissionOnboardingController.swift`](../Sources/TopSwitchApp/PermissionOnboardingController.swift), [`PermissionGuide.swift`](../Sources/TopSwitchApp/PermissionGuide.swift)
- Lifecycle, menu bar, and About links: [`AppDelegate.swift`](../Sources/TopSwitchApp/AppDelegate.swift), [`StatusMenuController.swift`](../Sources/TopSwitchApp/StatusMenuController.swift), [`AboutView.swift`](../Sources/TopSwitchApp/AboutView.swift)
- Scroll monitoring, gesture preview, and switching: [`EventTapService.swift`](../Sources/TopSwitchCore/EventTapService.swift), [`ScrollGestureRecognizer.swift`](../Sources/TopSwitchCore/ScrollGestureRecognizer.swift), [`GesturePreview.swift`](../Sources/TopSwitchApp/GesturePreview.swift), [`SpaceSwitcher.swift`](../Sources/TopSwitchCore/SpaceSwitcher.swift), [`NativeAppSwitcher.swift`](../Sources/TopSwitchCore/NativeAppSwitcher.swift), [`SwitchingChecks.swift`](../Sources/TopSwitchApp/SwitchingChecks.swift)
- Shortcuts and recording: [`Shortcuts.swift`](../Sources/TopSwitchCore/Shortcuts.swift), [`GlobalHotKeyMonitor.swift`](../Sources/TopSwitchApp/GlobalHotKeyMonitor.swift), [`ShortcutRecorderComponents.swift`](../Sources/TopSwitchApp/ShortcutRecorderComponents.swift)
- Local storage, exclusions, and timed pause: [`Models.swift`](../Sources/TopSwitchCore/Models.swift), [`SettingsWindowView.swift`](../Sources/TopSwitchApp/SettingsWindowView.swift), [`AppExclusions.swift`](../Sources/TopSwitchApp/AppExclusions.swift), [`SwitchingSession.swift`](../Sources/TopSwitchApp/SwitchingSession.swift), [`LaunchAtLoginManager.swift`](../Sources/TopSwitchApp/LaunchAtLoginManager.swift)

</details>

---

## Reporting bugs and security vulnerabilities

- **General bugs and feedback**: Open **Settings → About → Feedback** or use [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose). Redact personal usernames, paths, and document contents from screenshots and avoid posting raw system logs.
- **Security vulnerabilities**: Do not report security issues in public Issues. Submit a private report via [GitHub Security Advisories](https://github.com/Gotit-zhx/top-switch/security/advisories/new).
