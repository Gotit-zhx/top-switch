# TopSwitch User Guide

[Overview](../README.md) · [Website](https://gotit-zhx.github.io/top-switch/) · [Install](#install) · [First-time setup](#first-time-setup) · [Menu bar](#menu-bar-controls) · [Settings](#settings) · [FAQ](FAQ.md) · [Feedback](#feedback) · [简体中文](zh-Hans/GUIDE.md)

---

## Install

Requires **macOS 13 or later** (native on both Apple silicon and Intel Macs).

### Direct download

1. Download the latest `.dmg` from [**GitHub Releases**](https://github.com/Gotit-zhx/top-switch/releases/latest).
2. Open the DMG and drag **TopSwitch** into **Applications**.
3. Launch TopSwitch from Applications or Spotlight.

<details>
<summary><strong>macOS says it can’t verify the developer?</strong></summary>

TopSwitch is a free, self-signed open-source app and isn’t notarized through Apple’s paid program, so macOS may pause on first launch.

- Confirm you downloaded it from this repository’s [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) (you can also verify the matching `.sha256` file).
- Follow [Apple’s official instructions](https://support.apple.com/en-us/102445) under **System Settings → Privacy & Security** to allow it.
- If macOS ever warns that the file is damaged or harmful, stop and delete it instead of opening it.

</details>

### Homebrew

> Review the [cask definition](../Casks/topswitch.rb) (mirrored in [`Gotit-zhx/homebrew-tap`](https://github.com/Gotit-zhx/homebrew-tap)). Using the fully qualified cask name taps the repository and authorizes only `topswitch` automatically — no separate `brew tap` or `brew trust` step needed.

```bash
brew install --cask gotit-zhx/tap/topswitch
```

For upgrading, uninstalling, or verifying checksums, see [Homebrew & Verification (中文)](HOMEBREW.md).

---

## First-time setup

Until you grant Accessibility access, only the welcome window is available. Closing it quits TopSwitch.

<p align="center">
  <a href="assets/onboarding-sheet-en.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="assets/onboarding-sheet-en-dark.png">
      <img src="assets/onboarding-sheet-en.png" width="480" alt="TopSwitch welcome window with Allow in System Settings">
    </picture>
  </a>
</p>

1. Click **Allow in System Settings** or press Return.
2. Turn on **TopSwitch** in the permission list. If it’s missing, drag the TopSwitch row from the guide card into the list or click `+` to add it from Applications, then make sure its switch is on.
3. When you see **Access granted**, click **Get Started** (if previously paused, click **Resume** first).
4. Scroll anywhere in the menu bar to switch Spaces. Hold `⌥ Option` and scroll to pick an app, then release to confirm (you can try app switching even if you only have one Space).

If the pane doesn’t open automatically, go to **System Settings → Privacy & Security** and choose **Accessibility** (**Device Control and Data Access** on macOS 27 or later).

Once granted, TopSwitch unlocks Settings and applies your preferences. If you revoke access later, TopSwitch stops monitoring, closes Settings, hides its icons, and returns to the welcome window.

---

## Menu bar controls

- **Click** — Pause or resume TopSwitch, open **Settings…** (`⌘,`), or **Quit TopSwitch** (`⌘Q`). If monitoring is interrupted, choose **Restart Monitoring**.
- **Right-click** (or **Control-click**) — Pause for 5–60 minutes, adjust the exception rule for the frontmost app, open **Manage App Exceptions…**, or open **About TopSwitch**.
- **Option-click** — Open **Diagnostics…** or **Copy Diagnostic Summary**.

The default global shortcut for Settings is **`⌃⌥⌘,`**. If you hide the menu bar icon, reopen TopSwitch from Applications or Spotlight to reach Settings.

---

## Settings

Point anywhere in the menu bar and scroll with a mouse wheel or swipe with two fingers. When switching apps, release `⌥ Option` to confirm or press `Esc` to cancel. A gesture that starts inside a window keeps scrolling that window even if the pointer drifts into the menu bar.

After you resize Settings vertically, longer lists scroll within the height you chose. The window shrinks when the content gets shorter than that height. Changing tabs or languages recalculates the height.

<table>
  <tr>
    <th width="50%" align="center">Sensitivity</th>
    <th width="50%" align="center">App Exceptions</th>
  </tr>
  <tr>
    <td width="50%" align="center" valign="middle">
      <a href="assets/sensitivity-en.png">
        <picture>
          <source media="(prefers-color-scheme: dark)" srcset="assets/sensitivity-en-dark.png">
          <img src="assets/sensitivity-en.png" width="420" alt="Live gesture preview with swipe distance and scroll wheel interval sliders">
        </picture>
      </a>
    </td>
    <td width="50%" align="center" valign="middle">
      <a href="assets/exceptions-en.png">
        <picture>
          <source media="(prefers-color-scheme: dark)" srcset="assets/exceptions-en-dark.png">
          <img src="assets/exceptions-en.png" width="420" alt="App Exceptions pausing switching in specific apps">
        </picture>
      </a>
    </td>
  </tr>
</table>

- **Per-device directions** — Open **Direction…** under Space or App switching to invert horizontal and vertical directions independently for your mouse wheel and trackpad.
- **Shortcuts** — Choose **Swap Triggers** under **Switching** to exchange the Space and app gestures without resetting other preferences. Customize the global Settings shortcut under **General**.
- **Bypass Switching** — Hold the bypass key before you start scrolling to pass the gesture through. If you choose `⌥ Option`, both `⌥` and `⌃⌥` bypass switching. Pick triggers that leave out `⌥` or change the bypass key. If an older configuration assigns both actions the same trigger, app switching takes priority unless bypass applies.
- **Sensitivity & preview** — Test swipes in place and adjust trigger distance (`22 pt` default) or scroll wheel interval (`250 ms` default) without leaving your desktop.
- **App Exceptions** — Drag `.app` bundles into the list (or press `⌘N`) to disable switching in specific apps, search when listing more than 5 apps, or switch modes to enable switching **only** in listed apps.

---

## FAQ & Troubleshooting

<details>
<summary><strong>Why does TopSwitch need Accessibility access? Does it collect data?</strong></summary>

macOS requires Accessibility access to detect scrolling in the menu bar and trigger system Space or app-switcher shortcuts.

TopSwitch runs 100% locally without network requests, analytics, or automatic crash reporting. It never stores keystrokes, scroll history, or screen contents. See [Security & Privacy (中文)](SECURITY.md) for full details.

</details>

<details>
<summary><strong>Scrolling in the menu bar isn’t switching Spaces — what should I check?</strong></summary>

Open **Settings → General → Diagnostics** (or Option-click the menu bar icon → **Diagnostics…**) to inspect each display and system shortcut status. Press `⌘R` to refresh or `⌘[` to go back.

1. If you have only one desktop, open Mission Control and click `+` at the top right to add another.
2. In **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**, make sure **Move left a space** and **Move right a space** are enabled and use distinct shortcuts.

</details>

<details>
<summary><strong>Can I pause it during meetings, remote desktops, or games?</strong></summary>

- **Timed pause**: Right-click the menu bar icon → **Pause for** → 5, 15, 30, or 60 minutes.
- **Per-app exception**: Bring the app to the front, right-click the menu bar icon, and choose **Add … to exceptions** (in **Only use in listed apps** mode, choose **Stop switching in …**; an empty list in that mode pauses switching everywhere).

</details>

<details>
<summary><strong>Using LinearMouse, Mos, or other smooth-scrolling utilities?</strong></summary>

For a stepped wheel, TopSwitch prefers the raw delta when available. Trackpad swipes still use distance in points. If a utility forwards only processed events, the original wheel direction or step size may be lost. If it blocks scrolling at both the HID and session layers, TopSwitch won’t receive a gesture.

Try the preview in **Settings → Sensitivity**, then test in the target app. If only one app behaves differently, check its rules in LinearMouse or Mos.

</details>

<details>
<summary><strong>How do I reset settings or uninstall TopSwitch?</strong></summary>

- **Reset** — Confirm **Reset to Defaults…** in **Settings → General** to restore preferences and shortcuts, re-enable switching, clear app exceptions, and end timed pauses. Login items and system permissions stay unchanged.
- **Uninstall**: Quit TopSwitch and move it to the Trash, or run `brew uninstall --cask topswitch` (add `--zap` to also remove preferences).

</details>

---

## Feedback

You can reach feedback forms from [**Settings → About**](assets/about-en.png) or directly on GitHub (issues are public; please omit personal info):

- [Ask a question](https://github.com/Gotit-zhx/top-switch/issues/new?template=question.yml) · [Suggest a feature](https://github.com/Gotit-zhx/top-switch/issues/new?template=feature_request.yml) · [Report a bug](https://github.com/Gotit-zhx/top-switch/issues/new?template=bug_report.yml) · [Browse issues](https://github.com/Gotit-zhx/top-switch/issues)

---

**Companion app**: [**DockFlip**](https://github.com/Gotit-zhx/dock-flip) lets you click the active app’s Dock icon to hide, minimize, or cycle windows and right-click Mission Control previews to close. Both work independently. [Download DockFlip](https://github.com/Gotit-zhx/dock-flip/releases/latest) · [Docs Index](README.md) · [@Gotit-zhx](https://github.com/Gotit-zhx) · [MIT License](../LICENSE)
