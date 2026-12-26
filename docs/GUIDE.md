# TopSwitch User Guide

[Overview](../README.md) · [Website](https://gotit-zhx.github.io/top-switch/) · [Docs Index](README.md) · [FAQ](FAQ.md) · [Homebrew & SHA-256](HOMEBREW.md) · [Security & Privacy](SECURITY.md) · [简体中文](zh-Hans/GUIDE.md)

[Install](#install) · [First-time setup](#first-time-setup) · [Menu bar & General](#menu-bar-and-general-settings) · [Spaces & apps](#switching-spaces-and-apps) · [Directions & shortcuts](#directions-triggers-and-shortcuts) · [Sensitivity](#gesture-preview-and-sensitivity) · [Pause & exceptions](#timed-pause-and-app-exceptions) · [Feedback](#troubleshooting-and-feedback)

---

## Install

Requires **macOS 13 or later** (Apple Silicon and Intel Universal).

- **Direct download**: Download the latest `.dmg` from [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest), drag **TopSwitch.app** into **Applications**, and launch it from Applications or Spotlight.
- **Homebrew**: Install in one command via [`Gotit-zhx/homebrew-tap`](https://github.com/Gotit-zhx/homebrew-tap) (synced with [`Casks/topswitch.rb`](../Casks/topswitch.rb)):

```bash
brew install --cask gotit-zhx/tap/topswitch
```

> [!NOTE]
> TopSwitch uses a project self-signing certificate and is not notarized by Apple. If macOS pauses on first launch, see [Checksum verification](HOMEBREW.md#checksum-verification) and [Apple’s instructions](https://support.apple.com/en-us/102445).

---

## First-time setup

TopSwitch requires macOS **Accessibility** permission to recognize menu bar scrolling and trigger Space or app switching. Before permission is granted, only the welcome window is shown; menu bar icons, settings, and shortcuts remain unavailable.

1. Launch **TopSwitch** from **Applications**.
2. Click **Allow in System Settings** (or press Return). A guide card appears beside System Settings.
3. Turn on the switch next to **TopSwitch**. If it is not listed, drag the TopSwitch row from the guide card into the list—or click `+` to add it from Applications—then enable its switch.
4. Once **Access granted** appears, click **Get Started** (if previously paused, click **Resume** first).
5. Scroll anywhere on the menu bar to switch Spaces, or hold `⌥ Option` and scroll to pick an app, then release to confirm (app switching works even with a single Space).

<p align="center">
  <a href="assets/onboarding-sheet-en.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="assets/onboarding-sheet-en-dark.png">
      <img src="assets/onboarding-sheet-en.png" width="480" alt="TopSwitch welcome window with Allow in System Settings">
    </picture>
  </a>
</p>

> [!NOTE]
> - **Guide card did not appear?** Click **Allow in System Settings** again, or open **System Settings → Privacy & Security → Accessibility** (**Device Control and Data Access** on macOS 27+).
> - **Closing the welcome window**: Closing the window, pressing `⌘W`, or pressing `Esc` before granting access quits TopSwitch.
> - **Permission changes**: Once granted, future launches skip onboarding. If access is revoked later, TopSwitch stops monitoring and returns to the welcome window; re-enabling restores your saved preferences.

---

## Menu bar and General settings

- **Left-click**: Pause or resume TopSwitch, open **Settings…** (`⌘,`), or **Quit TopSwitch** (`⌘Q`). If monitoring is interrupted, choose **Restart Monitoring**.
- **Right-click** (or **Control-click**): Start a timed pause, adjust the exception rule for the frontmost app, open **Manage App Exceptions…**, or open **About TopSwitch**.
- **Option-click**: Open **Diagnostics…** to inspect displays and system shortcuts, or choose **Copy Diagnostic Summary**.

The default global shortcut for Settings is **`⌃⌥⌘,`**. If you hide the menu bar icon and disable the shortcut, reopen TopSwitch from Applications or Spotlight to open Settings.

After resizing the Settings window vertically, longer lists scroll within your chosen height; when content shrinks below that height, the window shrinks to fit. Switching tabs or languages recalculates window size automatically.

In **Settings → General**, you can:
- Enable or pause TopSwitch, switch between English and Simplified Chinese, open **Diagnostics**, and enable **Launch at Login**.
- Configure the global Settings shortcut.
- Toggle **Show Icon in Menu Bar** and **Show Icon in Dock** independently (hiding the menu bar icon reveals a **Quit TopSwitch** button at the bottom left of General; enabling the Dock icon also shows TopSwitch in `⌘Tab`).

<p align="center">
  <a href="assets/settings-window-en.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="assets/settings-window-en-dark.png">
      <img src="assets/settings-window-en.png" width="560" alt="TopSwitch Switching settings">
    </picture>
  </a>
</p>

---

## Switching Spaces and apps

Move the pointer onto the top menu bar of the target display and scroll—**the entire width of the menu bar responds**, without aiming at the TopSwitch icon.

| Default gesture | Behavior |
| --- | --- |
| Scroll wheel up, or two-finger swipe left on trackpad | Switch to the adjacent Space on the left |
| Scroll wheel down, or two-finger swipe right on trackpad | Switch to the adjacent Space on the right |
| Scroll starts inside a window and drifts into the menu bar | Continues scrolling that window; lift or stop and start on the menu bar to switch |

- At the leftmost or rightmost Space, further scrolling stays on the current Space without wrapping.
- In full-screen apps or with an auto-hidden menu bar, move the pointer to the top edge of the screen before scrolling.
- For stepped mouse wheels, TopSwitch prefers raw system deltas when available; see [mouse-tool troubleshooting](FAQ.md#third-party-tools-and-scenarios) if a smooth-scrolling utility alters direction or step size.
- With multiple displays, TopSwitch detects the menu bar on whichever display holds the pointer. Use **Diagnostics** to verify recognition after connecting or rearranging displays.

### App switching

Hold **`⌥ Option`** and scroll on the menu bar to open macOS’s native `⌘Tab` switcher. Keep holding `⌥ Option` to move through apps—the pointer can leave the menu bar once the switcher is open.

- **Confirm**: Release `⌥ Option`, or click an icon in the switcher.
- **Cancel**: Press `Esc` (default). Residual scroll momentum after confirming or canceling is ignored.
- **Modifierless mode**: Choose **Swap Triggers** in **Settings → Switching** to scroll for apps without holding a key; selection confirms automatically after roughly `0.85 s` of idle time, or immediately on Return or click.
- **Typing mid-switch**: Pressing ordinary letter keys such as `W` or `S` cancels selection and passes the keystroke through.

> [!NOTE]
> While macOS’s native `⌘Tab` switcher is open, pressing `Q` quits the highlighted app and `H` hides it—this is built-in macOS behavior. Press `Esc` and release modifiers first if you intend to resume typing.

---

## Directions, triggers, and shortcuts

In **Settings → Switching**, enable or disable **Switch Spaces** and **Switch Apps** independently. Click **Direction…** under either item to invert horizontal and vertical directions separately for mouse wheels and trackpads.

Click the trigger control on any row to change it or record a key combination (press `Esc` while recording to cancel):
- **Space & App triggers**: Choose **Scroll**, a single modifier, a modifier combination (hold the modifiers and release all to save), or **Swap Triggers**. When both actions are enabled, they must use distinct triggers.
- **Bypass Switching**: Hold the bypass key before scrolling to pass the gesture through to the window below. Any trigger containing the bypass key is suppressed (for example, `⌥` suppresses both `⌥` and `⌃⌥`); choose triggers without it or [change the bypass key](FAQ.md#how-do-i-resolve-trigger-key-conflicts).
- **Cancel App Switch**: Defaults to `Esc` and accepts a single non-modifier key (excluding `Tab`, `Q`, `H`, and Return).
- **Settings Shortcut**: Click the shortcut field in **Settings → General** to record a new combination (recording while disabled enables it automatically). Press `Delete` or click **Clear** to clear it; occupied combinations preserve the prior shortcut.

Clicking **Reset to Defaults…** at the bottom of **General** asks for confirmation, then restores default shortcuts and sensitivity, re-enables switching, **clears App Exceptions, and ends any timed pause**. Login Items and Accessibility permissions remain unchanged.

---

## Gesture preview and sensitivity

Open **Settings → Sensitivity**, pick **Spaces** or **Apps** in **Gesture Preview**, and scroll inside the dashed pad. **No trigger key is required and your current desktop does not switch** (preview works even while TopSwitch is paused). Click the reset arrow in the top-right corner to retry.

<p align="center">
  <a href="assets/sensitivity-en.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="assets/sensitivity-en-dark.png">
      <img src="assets/sensitivity-en.png" width="560" alt="TopSwitch Gesture Preview and Sensitivity settings">
    </picture>
  </a>
</p>

| Setting | Default | Adjustment guidance |
| --- | --- | --- |
| **Swipe trigger distance** | `22 pt` | Range `8–60 pt`. Increase (e.g. `32 pt`) if light brushes trigger switches; decrease (e.g. `16 pt`) if swipes frequently fall short. |
| **Scroll wheel interval** | `250 ms` | Range `100–600 ms`. Increase (e.g. `350 ms`) if one wheel detent skips multiple Spaces; decrease for faster repeated stepping. |
| **Prevent window scroll on Space switch** | On | When off, the Space-switching scroll event also passes to the underlying window; app switching still consumes scroll events to avoid drifting pages. |

Slider changes apply immediately; click the stepper arrows to adjust in `1 pt` or `10 ms` increments. Click **Undo Changes** to revert to values from before opening the window, or **Restore Defaults** to return to `22 pt` / `250 ms`.

---

## Timed pause and App Exceptions

Choose the pause mechanism that fits the situation:

| Scenario | Action | Resumes when |
| --- | --- | --- |
| Skip a single scroll gesture | Hold the configured **Bypass Switching** key while scrolling | Immediately upon releasing the key |
| Meetings or screen sharing | Right-click menu bar icon → **Pause for** → 5 / 15 / 30 / 60 min | Automatically when the timer expires, or via **Resume Now** |
| Remote desktops, presentations, or games | Bring app to front, right-click menu bar icon → **Add … to exceptions** | Automatically when switching away from that app |
| Stop using for an extended period | Choose **Pause TopSwitch** in the menu bar or turn off the switch in **General** | Manually re-enabled (persists across relaunch) |

In **Settings → App Exceptions**, both modes share one list:

<p align="center">
  <a href="assets/exceptions-en.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="assets/exceptions-en-dark.png">
      <img src="assets/exceptions-en.png" width="560" alt="TopSwitch App Exceptions settings">
    </picture>
  </a>
</p>

| Scope mode | Listed apps | Unlisted apps |
| --- | --- | --- |
| **Disable in listed apps (default)** | Switching paused | Switching active |
| **Only use in listed apps** | Switching active | Switching paused (empty list pauses everywhere) |

Add recent apps, drag one or more `.app` bundles onto the list, or press `⌘N` (**Add App…**) to pick from disk; click the minus button to remove. When more than 5 apps are listed, search by name or bundle identifier. TopSwitch matches by bundle identifier.

> [!NOTE]
> Timed pauses and App Exceptions apply concurrently: if the frontmost app is excluded, ending a timed pause still keeps switching paused while that app remains active.

---

## Troubleshooting and feedback

For Space switching diagnostics, system shortcuts, Mos / LinearMouse compatibility, or Login Items, see the [FAQ & Troubleshooting](FAQ.md).

Open [**Settings → About**](assets/about-en.png) (or right-click the menu bar icon → **About TopSwitch**) or use GitHub directly (issues are public; redact personal details):

- [Ask a question](https://github.com/Gotit-zhx/top-switch/issues/new?template=question.yml) · [Suggest a feature](https://github.com/Gotit-zhx/top-switch/issues/new?template=feature_request.yml) · [Report a bug](https://github.com/Gotit-zhx/top-switch/issues/new?template=bug_report.yml) · [Browse issues](https://github.com/Gotit-zhx/top-switch/issues)

---

**Companion app**: [**DockFlip**](https://github.com/Gotit-zhx/dock-flip) clicks active Dock icons to hide, minimize, or cycle windows and right-clicks Mission Control previews to close them. [Download DockFlip](https://github.com/Gotit-zhx/dock-flip/releases/latest) · [Docs Index](README.md) · [@Gotit-zhx](https://github.com/Gotit-zhx) · [MIT License](../LICENSE)
