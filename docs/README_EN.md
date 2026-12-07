<div align="center">

<img src="assets/app-icon.png" alt="TopSwitch Icon" width="112" height="112" />

# TopSwitch

**Scroll on the macOS menu bar to switch Spaces and apps**

[![macOS](https://img.shields.io/badge/macOS-13.0%2B-007AFF?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Arch](https://img.shields.io/badge/Apple%20Silicon%20%26%20Intel-Universal-111827)](#install)
[![Homebrew](https://img.shields.io/badge/Homebrew-Cask-FBB040?logo=homebrew&logoColor=white)](HOMEBREW.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-34C759.svg)](../LICENSE)

[简体中文](../README.md) | English

[Install](#install) · [Preview](#preview) · [Quick Start](#quick-start) · [Docs](README.md)

</div>

---

If you work across several macOS Spaces with a mouse, reaching for keyboard shortcuts or moving back to the trackpad every time gets old fast.

**TopSwitch** lets you move the pointer to the top menu bar and scroll your mouse wheel—or two-finger swipe on a trackpad—to switch Spaces left or right. Hold **`⌥ Option`** while scrolling on the menu bar to open and step through macOS's built-in **`⌘ + Tab`** App Switcher.

It is a lightweight, offline utility written in Swift with no external dependencies.

<table>
  <tr>
    <td align="center" width="50%">
      <img src="assets/demo-space-switch.svg" alt="Switch Spaces from the menu bar" width="420" />
      <br />
      <sub><strong>Switch Spaces</strong>: Move to the top menu bar and scroll or swipe</sub>
    </td>
    <td align="center" width="50%">
      <img src="assets/demo-app-switch.svg" alt="Hold Option and scroll to switch apps" width="420" />
      <br />
      <sub><strong>Switch Apps</strong>: Hold <code>⌥ Option</code> and scroll to drive native <code>⌘ + Tab</code></sub>
    </td>
  </tr>
</table>

---

## What It Does

- **Works across the whole menu bar**: Move your pointer anywhere along the top edge—no need to aim at a tiny icon. Supports multi-monitor setups (side-by-side or stacked), MacBook notch displays, and fullscreen app Spaces.
- **Native `⌘ + Tab` app switching (`⌥ Option + Scroll`)**: Drives the real macOS App Switcher. Release `⌥` to switch, press `Esc` to cancel, or use `Q`, `H`, and mouse clicks just like usual. Outside the menu bar, `⌥ + Scroll` is left untouched so zooming in apps keeps working normally.
- **Separate direction toggles**: Mouse wheel vertical, mouse wheel horizontal, trackpad vertical, and trackpad horizontal each have their own invert toggle. Space switching and `⌥ Option` app switching share the same direction settings.
- **Built to avoid accidental switches**:
  - Stops at the leftmost and rightmost Space instead of bouncing back;
  - Ignores trackpad momentum and minor wheel bounce so one swipe moves one Space;
  - Won't fire when you scroll a page and your pointer drifts up into the menu bar;
  - Works alongside smooth-scrolling tools like LinearMouse and Mos.
- **Quiet in the background**: Minimal CPU and memory footprint when idle. You can also hide the menu bar icon and open Preferences anytime with **`⌃⌥⌘ ,`**.
- **Offline and private**: No network requests, no analytics, and no keystroke logging. See [SECURITY.md](SECURITY.md).

---

## Preview

<table>
  <tr>
    <td align="center" width="56%" rowspan="2">
      <img src="assets/settings-window.png" alt="TopSwitch Settings Window" width="420" />
      <br />
      <sub><strong>Settings Window</strong><br />Separate vertical/horizontal toggles for mouse and trackpad with a live direction preview</sub>
    </td>
    <td align="center" width="44%">
      <img src="assets/popover-card.png" alt="TopSwitch Menu Bar Popover" width="248" />
      <br />
      <sub><strong>Menu Bar Popover</strong><br />Quick status check, pause toggle, and shortcut to Settings</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="44%">
      <img src="assets/onboarding-sheet.png" alt="TopSwitch Accessibility Onboarding" width="300" />
      <br />
      <sub><strong>Accessibility Setup</strong><br />Open System Settings and toggle TopSwitch on—or drag the app icon straight in</sub>
    </td>
  </tr>
</table>

---

## Install

### Option 1: Homebrew (Recommended)

Works on Apple Silicon and Intel Macs, and keeps your Accessibility permission intact across upgrades:

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust gotit-zhx/top-switch
brew install --cask topswitch
```

> Note: Homebrew 7+ asks you to run `brew trust` once for third-party taps (skip that line on older Homebrew versions). Upgrade with `brew upgrade --cask topswitch`, or uninstall completely with `brew uninstall --cask --zap topswitch`. See [HOMEBREW.md](HOMEBREW.md) for more.

### Option 2: Download DMG (GitHub Releases)

1. Download the latest `TopSwitch-x.y.z.dmg` from [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases).
2. Open the DMG and drag `TopSwitch.app` into **Applications**.
3. Because this is an open-source app without paid Apple notarization, macOS may warn that the app is damaged or from an unverified developer on first launch. Run this once in Terminal to clear the quarantine flag:
   ```bash
   xattr -cr /Applications/TopSwitch.app
   ```

<details>
<summary><strong>Option 3: Build from Source (Command Line Tools only, no full Xcode needed)</strong></summary>

```bash
git clone https://github.com/Gotit-zhx/top-switch.git
cd top-switch
make install
```

</details>

---

## Quick Start

1. Open **TopSwitch** from Applications or Spotlight.
2. When the setup window appears, click **Open System Settings** and enable **TopSwitch** under **Accessibility** (or drag the app icon into the list). It starts working immediately—no restart needed.
3. Move your pointer to the top menu bar and scroll.

| Action | How |
| --- | --- |
| Switch Left / Right Space | Pointer in the top menu bar + scroll wheel or two-finger swipe |
| Switch Apps (native `⌘ + Tab`) | Pointer in the top menu bar + hold **`⌥ Option`** and scroll, release `⌥` |
| Cancel / Quit / Hide highlighted app | Press **`Esc`** / **`Q`** / **`H`** while the switcher is open |
| Open Settings (even with icon hidden) | Press **`⌃⌥⌘ ,`** or launch **TopSwitch** again |

---

## Documentation

- [Documentation Index](README.md)
- [User Guide & FAQ (Chinese)](GUIDE.md)
- [Homebrew & Release Guide](HOMEBREW.md)
- [Changelog](CHANGELOG.md)
- [Security & Privacy](SECURITY.md)
- [Contributing & Architecture](CONTRIBUTING.md)

## License

[MIT License](../LICENSE)
