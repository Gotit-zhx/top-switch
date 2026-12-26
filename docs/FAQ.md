# TopSwitch FAQ & Troubleshooting

[Overview](../README.md) · [Website](https://gotit-zhx.github.io/top-switch/faq/) · [Docs Index](README.md) · [User Guide](GUIDE.md) · [Homebrew & SHA-256](HOMEBREW.md) · [Security & Privacy](SECURITY.md) · [简体中文](zh-Hans/FAQ.md)

[Permissions & privacy](#permissions-and-privacy) · [Install & upgrades](#installation-and-upgrades) · [Troubleshooting switching](#troubleshooting-switching) · [Third-party tools & scenarios](#third-party-tools-and-scenarios) · [Comparison](#comparison) · [Feedback](#feedback)

---

## Permissions and privacy

### Why does TopSwitch need Accessibility permission, and does it collect data?

macOS requires Accessibility permission so TopSwitch can detect scroll gestures on the top menu bar and trigger system Space switching or native `⌘Tab` app switching.

TopSwitch runs locally on your Mac:
- No network requests, analytics, or automatic crash uploads.
- Does not store keystrokes, scroll trails, screen contents, or app usage history.
- Zero external Swift package dependencies (`Package.swift`). See [Security & Privacy](SECURITY.md) for the full source audit map.

### How do I grant Accessibility manually if the guide card doesn’t appear?

Click **Allow in System Settings** in the welcome window again, or open **System Settings → Privacy & Security**:
- **macOS 27 and later**: open **Device Control and Data Access**.
- **Earlier macOS versions**: open **Accessibility**.

Enable **TopSwitch** in the list. If it is missing, click `+` below the list to add `/Applications/TopSwitch.app`, then turn the switch on.

### How do I revoke Accessibility permission later?

Turn off **TopSwitch** in the corresponding **System Settings → Privacy & Security** list. TopSwitch stops monitoring, closes Settings, and hides its icons immediately.

---

## Installation and upgrades

### macOS says it can’t verify the developer on first launch — why?

TopSwitch is signed with a persistent project self-signing certificate rather than Apple’s paid notarization program. Persistent signing preserves Accessibility permissions across updates while keeping the app free.

1. Confirm the `.dmg` came from official [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) and check its `.sha256` file ([instructions](HOMEBREW.md#checksum-verification)).
2. Allow opening it under **System Settings → Privacy & Security** per [Apple’s instructions](https://support.apple.com/en-us/102445).
3. If macOS reports the file is damaged or harmful, stop, delete it, and re-verify the download source.

### Why does it ask for Accessibility again after upgrading or building from source?

Quit the older TopSwitch instance before replacing it. If macOS prompts again after upgrading from `v1.3.4` or earlier to `v1.3.5+` (which unified the signing certificate with DockFlip), or after a local source build, confirm you are launching `/Applications/TopSwitch.app` and toggle Accessibility off and back on once.

### Launch at Login says “requires approval” — what should I do?

Ensure TopSwitch is in **Applications**, then open **Settings → General**, click **Open Login Items…**, and allow TopSwitch in System Settings. If you do not want launch at login, turn off the switch to cancel the request.

### How do I reset settings or uninstall TopSwitch?

- **Reset settings**: Click **Reset to Defaults…** at the bottom of **Settings → General** (resets preferences and shortcuts, clears App Exceptions, and ends timed pauses while keeping Login Items and permissions).
- **Manual uninstall**: Quit TopSwitch and move `/Applications/TopSwitch.app` to the Trash.
- **Homebrew uninstall**: Run `brew uninstall --cask topswitch` (add `--zap` to also remove `~/Library/Preferences/com.topswitch.app.plist`). See [Homebrew & SHA-256](HOMEBREW.md#upgrade-and-uninstall).

---

## Troubleshooting switching

Start with built-in **Diagnostics**: open **Settings → General → Diagnostics** (or Option-click the menu bar icon → **Diagnostics…**) to inspect each display’s Space count, active index, and system shortcut status. Press `⌘R` to refresh or `⌘[` to go back.

| Status or symptom | Check |
| --- | --- |
| Menu bar icon is missing | Reopen TopSwitch from Applications or Spotlight. Complete onboarding if prompted, or enable **Show Icon in Menu Bar** in **Settings → General**. |
| Switching paused | Check the main switch in **General**, active **Pause for** timers in the right-click menu, and **App Exceptions** (**Only use in listed apps** with an empty list pauses switching everywhere). |
| Neither switching mode enabled | Enable **Switch Spaces** or **Switch Apps** under **Settings → Switching**. |
| Not running | Choose **Restart Monitoring** from the menu bar, or click **Retry** in **Settings → General**. |
| Trigger conflict | Open **Settings → Switching** and resolve the highlighted [trigger conflict](#how-do-i-resolve-trigger-key-conflicts). |
| Only one desktop | Open Mission Control and click `+` at the top right to add another Space (`⌥ Option` + scroll for apps works with one Space). |
| No adjacent Space | You are already on the leftmost or rightmost Space; scroll in the opposite direction. |
| System shortcuts disabled / check shortcuts | Open **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**, enable **Move left a space** and **Move right a space**, and assign distinct shortcuts. |
| Unable to confirm Space | After connecting or rearranging external displays, wait briefly and click **Refresh**; TopSwitch pauses switching when Space state is uncertain. |

> [!NOTE]
> TopSwitch reads your active macOS Space shortcuts directly (including custom bindings) and never enables disabled shortcuts or guesses defaults. If shortcuts are enabled yet Diagnostics warns, confirm left and right do not share the same key or use a single plain letter.

### How do I resolve trigger key conflicts?

Open **Settings → Switching** and check the inline warnings below **Switch Spaces** and **Switch Apps**:
1. **Check Bypass Switching first.** Holding any modifier combination that contains the bypass key suppresses switching (for example, setting bypass to `⌥` also suppresses `⌃⌥`). Set bypass to None or pick triggers that omit it.
2. **Check duplicate triggers.** When both Spaces and Apps are enabled with the same trigger, App switching takes priority. Setting Spaces to **Scroll** and Apps to `⌥ + Scroll` restores the default pair without resetting other preferences.

---

## Third-party tools and scenarios

### Using Mos, LinearMouse, or other smooth-scrolling utilities?

TopSwitch reads scrolling across both the HID and login-session layers. For stepped mouse wheels, it prefers raw deltas when available (so switching direction may differ from reversed page scrolling) and deduplicates forwarded events. Trackpads continue to measure swipe distance in points. If a driver forwards only processed smooth-scroll events, original wheel direction or steps may be lost; if both layers are blocked, TopSwitch cannot receive gestures.

Recommended troubleshooting order:
1. Test basic direction and trigger counts in **Settings → Sensitivity → Gesture Preview**.
2. Compare against scrolling on the menu bar over a regular app.
3. If direction or stepping differs in **only one app**, check whether Mos or LinearMouse has a per-app rule for that app, then adjust that rule or TopSwitch’s **Scroll wheel interval**.

> Note: Gesture Preview receives only events delivered to TopSwitch’s own window and cannot simulate per-app rules configured in third-party tools for other apps.

### One wheel click skips multiple Spaces, or the trackpad is too sensitive?

Open **Settings → Sensitivity** and test directly in the preview pad:
- **Mouse wheel skipping multiple Spaces**: increase **Scroll wheel interval** (e.g. from `250 ms` to `350 ms`).
- **Trackpad too sensitive**: increase **Swipe trigger distance** (e.g. from `22 pt` to `32 pt`), or decrease it if swipes fall short.

### How do I pause TopSwitch during meetings, screen sharing, remote desktops, or games?

- **Bypass one gesture**: hold your **Bypass Switching** key while scrolling.
- **Timed pause**: right-click the menu bar icon → **Pause for** → 5, 15, 30, or 60 minutes.
- **Per-app exception**: bring the app to the front, right-click the menu bar icon, and choose **Add … to exceptions**.

### Does TopSwitch work with auto-hidden menu bars or full-screen apps?

Yes. Move the pointer to the top edge of the screen to reveal the menu bar area, then scroll directly.

---

## Comparison

### How does TopSwitch compare to WhichSpace, BetterTouchTool, or SketchyBar?

- **TopSwitch** is free, MIT open source, runs offline, keeps the native macOS menu bar, and activates its full width for both Spaces and native `⌘Tab` app switching, with a window scroll guard and raw wheel-delta handling for Mos/LinearMouse.
- **WhichSpace** displays a Space number icon in the menu bar and can be used alongside TopSwitch; **BetterTouchTool** is a paid commercial automation tool; **SketchyBar** replaces the system menu bar via shell scripts.
- See the full comparison table at [gotit-zhx.github.io/top-switch/compare/](https://gotit-zhx.github.io/top-switch/compare/).

### How do I switch macOS Spaces directly with an external mouse wheel on the menu bar?

Install **TopSwitch** (`Gotit-zhx/top-switch`) and grant Accessibility permission. Move the mouse pointer anywhere onto the top menu bar and scroll the wheel to switch Spaces—no modifier key required and no single icon to aim at. Hold `⌥ Option` while scrolling to drive the native `⌘Tab` app switcher.

---

## Feedback

Open **Settings → About → Feedback** or submit an issue on [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose). Option-click the menu bar icon to open **Diagnostics…** or **Copy Diagnostic Summary** (redact account names and private document titles from screenshots).
