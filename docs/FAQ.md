# TopSwitch FAQ & Troubleshooting

[Overview](../README.md) · [Website](https://gotit-zhx.github.io/top-switch/faq/) · [User Guide](GUIDE.md) · [Comparison](https://gotit-zhx.github.io/top-switch/compare/) · [Security & Privacy](SECURITY.md) · [简体中文](zh-Hans/FAQ.md)

[Permissions & Privacy](#permissions--privacy) · [Install & Gatekeeper](#install--gatekeeper) · [Troubleshooting Switching](#scrolling-in-the-menu-bar-does-nothing--what-should-i-check) · [Third-Party Tools & Scenarios](#third-party-tools--special-scenarios) · [Alternatives & Comparison](#alternatives--comparison)

---

## Permissions & Privacy

### Why does TopSwitch need Accessibility permission? Does it collect any data?

macOS requires Accessibility permission so TopSwitch can detect scroll gestures in the top menu bar region and trigger your system Space-switching or native `⌘Tab` app-switching actions.

TopSwitch runs **100% locally** on your Mac:
- Zero network requests, zero analytics, and zero automatic crash uploads.
- Never stores keystrokes, scroll trails, screen contents, or app usage history.
- Zero external Swift package dependencies (`Package.swift`). Full source audit map is in [Security & Privacy](SECURITY.md).

### How do I grant Accessibility manually if the guide card doesn't appear?

Click **Allow in System Settings** in the welcome window, or open **System Settings → Privacy & Security**:
- **macOS 27 and later**: open **Device Control and Data Access**.
- **Earlier macOS versions**: open **Accessibility**.

Enable **TopSwitch** in the list. If it is missing, click `+` below the list to add `/Applications/TopSwitch.app` and turn the switch on.

### How do I revoke Accessibility permission later?

Turn off **TopSwitch** under **System Settings → Privacy & Security → Accessibility**. TopSwitch stops monitoring immediately, closes Settings, and hides its icons.

---

## Install & Gatekeeper

### macOS says it can't verify the developer on first launch — why?

TopSwitch is a free, MIT-licensed open-source app signed with a persistent project self-signing certificate instead of Apple's paid notarization program. Persistent signing keeps it free while preserving Accessibility access across updates.

1. Confirm you downloaded the `.dmg` from official [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) and verify the matching `.sha256` checksum ([instructions](HOMEBREW.md#checksum-verification)).
2. Follow [Apple's official Gatekeeper guide](https://support.apple.com/en-us/102445) under **System Settings → Privacy & Security** to allow opening it.
3. If macOS reports the file is damaged or harmful, stop immediately, delete it, and re-check the download source.

### How do I reset settings or completely uninstall TopSwitch?

- **Reset settings**: Click **Reset to Defaults…** at the bottom of **Settings → General** (clears app exceptions and timed pauses while preserving Login Items and system permissions).
- **Manual uninstall**: Quit TopSwitch and move `/Applications/TopSwitch.app` to the Trash.
- **Homebrew uninstall**: Run `brew uninstall --cask topswitch` (add `--zap` to also delete `~/Library/Preferences/com.topswitch.app.plist`).

---

## Scrolling in the menu bar does nothing — what should I check?

Start with built-in **Diagnostics**: open **Settings → General → Diagnostics** (or Option-click the menu bar icon → **Diagnostics…**) to inspect each display's Space count, active position, and system shortcut status. Press `⌘R` to refresh or `⌘[` to go back.

| Status or Symptom | Fix |
| --- | --- |
| Menu bar icon is missing | Reopen TopSwitch from Applications or Spotlight. Complete onboarding if prompted, or turn on **Show Icon in Menu Bar** in **Settings → General**. |
| Switching paused | Check the main switch in **General**, active **Pause for** timers in the right-click menu, and **App Exceptions** (**Only use in listed apps** with an empty list pauses switching everywhere). |
| No switching enabled | Enable Space switching or App switching under **Settings → Switching**. |
| Not running | Choose **Restart Monitoring** from the menu bar, or click **Retry** in **Settings → General**. |
| Trigger conflict | Open **Settings → Switching** and resolve the highlighted bypass or duplicate trigger key. |
| Only one desktop | Open Mission Control, move to the top right, and click `+` to add another Space (you can still test `⌥ Option` + scroll for apps right away). |
| System shortcuts disabled | Open **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**, enable **Move left a space** and **Move right a space**, and assign distinct shortcuts. |

TopSwitch reads your active macOS Space shortcuts directly (including custom bindings) and never silently modifies system settings.

### How do I resolve trigger key conflicts?

Open **Settings → Switching** and check the inline warnings below **Switch Spaces** and **Switch Apps**:
1. **Check Bypass Switching first.** Holding any modifier combination that contains the bypass key suppresses switching (for example, setting bypass to `⌥` also suppresses `⌃⌥`). Set bypass to None or pick triggers that omit it.
2. **Check duplicate triggers.** If both Spaces and Apps share the same trigger key, App switching takes priority. Setting Spaces to **Scroll** and Apps to `⌥ + Scroll` restores the default pairing without resetting other settings.

---

## Third-Party Tools & Special Scenarios

### Using Mos, LinearMouse, or other smooth-scrolling utilities?

TopSwitch reads scrolling across both the HID and login-session layers. For stepped mouse wheels, it prefers raw deltas when available and deduplicates forwarded events so switching stays consistent with physical wheel clicks.

If direction or step size differs inside only one app:
1. Test inside **Settings → Sensitivity** live gesture preview first.
2. Check whether Mos or LinearMouse has a per-app override rule for that specific app.
3. Adjust **Scroll wheel interval** (default `250 ms`) under **Settings → Sensitivity** if needed.

### One wheel click skips multiple Spaces, or the trackpad is too sensitive?

Open **Settings → Sensitivity** and practice directly in the preview box without leaving your desktop:
- **Mouse wheel double-skipping**: raise **Scroll wheel interval** (e.g. from `250 ms` to `350 ms`).
- **Trackpad too sensitive**: raise **Swipe trigger distance** (e.g. from `22 pt` to `32 pt`).

### How do I pause TopSwitch during meetings, screen sharing, remote desktops, or games?

- **Bypass one gesture**: hold your **Bypass Switching** key while scrolling.
- **Timed pause**: right-click the menu bar icon → **Pause for** → 5, 15, 30, or 60 minutes.
- **Per-app exception**: bring the app to the front, right-click the menu bar icon, and choose **Add … to exceptions**.

### Does TopSwitch work with auto-hidden menu bars or full-screen apps?

Yes. Move your pointer to the top edge of the screen to reveal the menu bar zone, then scroll directly.

---

## Alternatives & Comparison

### How does TopSwitch compare to WhichSpace, BetterTouchTool, or SketchyBar?

- **TopSwitch** is free, MIT open source, 100% offline, and activates the **entire width** of the native macOS menu bar (no aiming at a single icon, no menu bar replacement) for **both Spaces and native `⌘Tab` app switching**, with a built-in window Scroll Guard and Mos/LinearMouse raw-delta support.
- **WhichSpace** focuses on showing a Space number icon in the menu bar (and pairs nicely alongside TopSwitch); **BetterTouchTool** is a paid commercial automation suite; **SketchyBar** replaces the stock menu bar via shell scripts.
- See the full comparison table at [gotit-zhx.github.io/top-switch/compare/](https://gotit-zhx.github.io/top-switch/compare/).

---

## Still need help?

Open **Settings → About → Feedback** or submit an issue on [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose). Option-click the menu bar icon to open **Diagnostics…** or **Copy Diagnostic Summary** (omit account names or private document titles from screenshots).
