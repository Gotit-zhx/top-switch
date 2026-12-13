<p align="center">
  <img src="assets/app-icon.png" width="104" height="104" alt="TopSwitch app icon">
</p>

<h1 align="center">TopSwitch</h1>

<p align="center">
  Scroll in the menu bar to switch Spaces. Hold Option to switch apps.
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><img src="https://img.shields.io/github/v/release/Gotit-zhx/top-switch?label=release&color=0EA5E9&style=flat-square" alt="Latest Release"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-334155?style=flat-square" alt="macOS 13+">
  <a href="../LICENSE"><img src="https://img.shields.io/badge/license-MIT-16A34A?style=flat-square" alt="MIT License"></a>
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>Download</strong></a> ·
  <a href="#see-how-it-works">Screenshots</a> ·
  <a href="#install">Install</a> ·
  <a href="../README.md">中文</a>
</p>

<p align="center">
  <a href="assets/settings-window-en.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="assets/settings-window-en-dark.png">
      <img src="assets/settings-window-en.png" width="860" alt="TopSwitch with App Switching Direction open, showing separate mouse wheel and trackpad controls">
    </picture>
  </a>
</p>

## See how it works

Point anywhere in the menu bar and scroll with a mouse wheel or swipe with two fingers. When switching apps, release `⌥ Option` to confirm or press `Esc` to cancel.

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
          <img src="assets/sensitivity-en.png" width="420" alt="A simulated switch to the left with sliders for swipe distance and scroll wheel interval">
        </picture>
      </a>
    </td>
    <td width="50%" align="center" valign="middle">
      <a href="assets/exceptions-en.png">
        <picture>
          <source media="(prefers-color-scheme: dark)" srcset="assets/exceptions-en-dark.png">
          <img src="assets/exceptions-en.png" width="420" alt="Switching paused in Maps, Photos and Preview only">
        </picture>
      </a>
    </td>
  </tr>
</table>

- **Directions** — Set horizontal and vertical directions independently for your mouse wheel and trackpad. Spaces and apps can use different directions.
- **Sensitivity** — Try different swipe distances and scroll wheel intervals without leaving your desktop.
- **App Exceptions** — Drag apps into the list to pause switching there or enable it only there.

A gesture that starts in a window keeps scrolling that window, even if the pointer reaches the menu bar. Start a fresh gesture in the menu bar to switch.

<details>
<summary>View animated examples</summary>

<table>
  <tr>
    <td width="33%" align="center">
      <img src="assets/demo-space-switch.svg" width="100%" alt="Switch Spaces"><br>
      <sub>Switch Spaces</sub>
    </td>
    <td width="33%" align="center">
      <img src="assets/demo-app-switch.svg" width="100%" alt="Switch apps"><br>
      <sub>Switch apps</sub>
    </td>
    <td width="33%" align="center">
      <img src="assets/demo-smart-zone.svg" width="100%" alt="Keep scrolling a window"><br>
      <sub>Keep scrolling a window</sub>
    </td>
  </tr>
</table>

</details>

---

## Install

Requires **macOS 13 or later** (native on both Apple Silicon and Intel Macs).

### Option 1: Direct download (recommended for most people)

1. Grab the latest `.dmg` file from [**Releases**](https://github.com/Gotit-zhx/top-switch/releases/latest).
2. Double-click the DMG and drag **TopSwitch** into your **Applications** folder.
3. Open TopSwitch from Applications or Spotlight.

<details>
<summary><strong>macOS says it can’t verify the developer?</strong></summary>

TopSwitch is a free, self-signed open-source app and isn’t notarized through Apple’s paid program, so macOS may pause the first time you open it.

- Make sure you downloaded it from this repository’s [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) (you can also check the matching `.sha256` file).
- To allow it once, follow [Apple’s official instructions](https://support.apple.com/en-us/102445) under **System Settings → Privacy & Security**.
- If macOS ever warns that the file is damaged or harmful, stop and delete it instead of opening it.

</details>

### Option 2: Homebrew

> Review the [cask definition](../Casks/topswitch.rb) before trusting it. If your Homebrew version doesn’t include `brew trust`, skip the second line.

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust --cask gotit-zhx/top-switch/topswitch
brew install --cask topswitch
```

For upgrading or uninstalling, see [Homebrew & Verification (中文)](HOMEBREW.md).

---

## First-time setup

Until you grant access, only the welcome window is available. Closing it quits TopSwitch.

<p align="center">
  <a href="assets/onboarding-sheet-en.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="assets/onboarding-sheet-en-dark.png">
      <img src="assets/onboarding-sheet-en.png" width="480" alt="TopSwitch welcome window with Allow in System Settings">
    </picture>
  </a>
</p>

1. Click **Allow in System Settings** or press Return.
2. Turn on **TopSwitch** in the permission list. If it’s missing, drag the TopSwitch row from the guide into the list or click `+` to add the app. Make sure its switch is on.
3. When you see **Access granted**, click **Get Started**. If you previously paused TopSwitch, click **Resume** first.
4. Scroll in the menu bar to switch Spaces. Hold `⌥ Option` and scroll to pick an app, then release to confirm. You can try app switching even if you have only one Space.

If the pane doesn’t open, go to **System Settings → Privacy & Security**. Choose **Device Control and Data Access** on macOS 27 or later, or **Accessibility** on earlier versions.

Granting access unlocks Settings. TopSwitch then uses your preferences for its menu bar icon and global shortcut. If you revoke access, TopSwitch stops monitoring, closes Settings, hides its icons, and returns to the welcome window.

### Menu bar controls

- **Click** the icon to pause or resume TopSwitch, open **Settings…** (`⌘,`), or choose **Quit TopSwitch** (`⌘Q`). If monitoring stops unexpectedly, choose **Restart Monitoring**.
- **Right-click** or **Control-click** to pause for a set time, change the rule for the frontmost app, choose **Manage App Exceptions…**, or open **About TopSwitch**.
- **Option-click** to choose **Diagnostics…** or **Copy Diagnostic Summary**.

The default global shortcut for Settings is `⌃⌥⌘,`. If you hide the menu bar icon, you can also reopen TopSwitch from Applications or Spotlight.

---

## Quick FAQ

<details>
<summary><strong>Why does it need Accessibility permission? Does it phone home?</strong></summary>

macOS requires Accessibility access to detect scrolling in the menu bar and trigger system Space or app-switcher shortcuts.

TopSwitch runs locally without analytics or automatic crash reporting. It doesn’t record keystrokes, scroll history, or screen contents. For details, see [Security & Privacy (中文)](SECURITY.md).

</details>

<details>
<summary><strong>Scrolling in the menu bar isn’t switching Spaces — what should I check?</strong></summary>

Open **Settings → General → Diagnostics** to check the current display and system shortcuts. Press `⌘R` to refresh or `⌘[` to go back.

1. You only have one desktop Space (open Mission Control and click `+` at the top right to add another).
2. macOS’s Mission Control shortcuts **Move left a space** / **Move right a space** are turned off in **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**. TopSwitch respects your system shortcut choices and never enables them behind your back.

</details>

<details>
<summary><strong>Can I pause it during meetings, remote desktops, or games?</strong></summary>

Right-click the menu bar icon and choose **Pause for** to pause for 5, 15, 30, or 60 minutes. To pause in a specific app, bring it to the front and right-click the menu bar icon. In the default mode, choose **Add … to exceptions**. If you use **Only use in listed apps**, choose **Stop switching in …** to remove that app. An empty list in this mode pauses switching everywhere.

</details>

---

## Companion app

TopSwitch and [**DockFlip**](https://github.com/Gotit-zhx/dock-flip) are sister open-source utilities for the two edges of your Mac screen — **TopSwitch handles the top edge (the menu bar), and DockFlip handles the bottom edge (the Dock)**. Each works completely on its own, and together they make one-handed mouse navigation feel effortless.

<p align="center">
  <img src="assets/series-companion.svg" alt="TopSwitch and DockFlip macOS screen-edge companion suite" width="100%">
</p>

| App | Screen edge | What it does | Links |
| --- | --- | --- | --- |
| **TopSwitch** (this repo) | Top · Menu Bar | Scroll in the menu bar to switch Spaces, or hold `⌥ Option` to switch apps | [Download](https://github.com/Gotit-zhx/top-switch/releases/latest) |
| [**DockFlip**](https://github.com/Gotit-zhx/dock-flip) | Bottom · Dock | Click the active app’s Dock icon to hide or minimize it | [Repo](https://github.com/Gotit-zhx/dock-flip) · [Download](https://github.com/Gotit-zhx/dock-flip/releases/latest) |

---

## Feedback & docs

Use the links below or choose a form from [**Settings → About**](assets/about-en.png) under **Feedback**. GitHub issues are public, so please leave out personal information.

- [Ask a question](https://github.com/Gotit-zhx/top-switch/issues/new?template=question.md) · [Suggest a feature](https://github.com/Gotit-zhx/top-switch/issues/new?template=feature_request.md) · [Report a bug](https://github.com/Gotit-zhx/top-switch/issues/new?template=bug_report.md) · [Browse issues](https://github.com/Gotit-zhx/top-switch/issues)

<p align="center">
  <a href="GUIDE.md">User Guide (中文)</a> ·
  <a href="README.md">Docs Index</a> ·
  <a href="HOMEBREW.md">Homebrew</a> ·
  <a href="SECURITY.md">Security</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

<p align="center">
  <sub>Made by <a href="https://github.com/Gotit-zhx">@Gotit-zhx</a> &nbsp;·&nbsp; <a href="../LICENSE">MIT License</a></sub>
</p>
