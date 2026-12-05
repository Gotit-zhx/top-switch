<div align="center">

<img src="assets/app-icon.png" alt="TopSwitch Icon" width="112" height="112" />

# TopSwitch

**Switch macOS Spaces & drive the native Command+Tab App Switcher right from the Menu Bar**

[![macOS](https://img.shields.io/badge/macOS-13.0%2B-007AFF?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Arch](https://img.shields.io/badge/Apple%20Silicon%20%26%20Intel-Universal-111827)](#install)
[![Homebrew](https://img.shields.io/badge/Homebrew-Cask-FBB040?logo=homebrew&logoColor=white)](HOMEBREW.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-34C759.svg)](../LICENSE)

[简体中文](../README.md) | English

[Install](#install) · [Preview](#preview) · [Quick Start](#quick-start) · [Docs Hub](README.md)

</div>

---

**TopSwitch** turns the entire top menu bar of any macOS display into a fluid navigation strip. Move your pointer to the top edge and **scroll your mouse wheel** or **two-finger swipe on your trackpad** to switch Spaces effortlessly. Hold **`⌥ Option`** while scrolling in the menu bar to summon and step through macOS's **genuine native `⌘ + Tab` App Switcher**.

Built purely with native Swift, zero third-party dependencies, and 100% offline privacy.

<p align="center">
  <img src="assets/workflow-diagram.svg" alt="TopSwitch Menu Bar Workflow" width="820" />
</p>

---

## Highlights

- **Full-Width Menu Bar Trigger**: Works across single and multi-monitor layouts (horizontal or stacked), MacBook notch displays, and fullscreen app Spaces.
- **Native `⌘ + Tab` App Switching (`⌥ Option + Scroll`)**: Drives macOS's real system App Switcher HUD; release `⌥` to confirm, press `Esc` to cancel, or use native `Q` / `H` / click actions. Outside the menu bar, `⌥ + Scroll` passes straight through untouched so zooming in apps never breaks.
- **Mouse Wheel & Trackpad Ready**: Automatically adapts to macOS "Natural Scrolling" and provides **independent inversion toggles** for Mouse Wheel and Trackpad Gestures — compatible out of the box with **Mos**, **LinearMouse**, and **Scroll Reverser**.
- **Boundary Guard & Anti-Accidental Protection**: Prevents edge-of-space bounce-backs at the leftmost/rightmost desktop, ignores trackpad momentum, and avoids accidental switches when scrolling from a window into the menu bar.
- **Native Apple Design**: Minimalist Control-Center popover, macOS System-Settings-style preferences window, optional hidden menu bar icon mode (`⌃⌥⌘ ,` to summon anytime), and effortless drag-to-authorize Accessibility setup.
- **Private & Offline by Design**: Zero network requests, zero telemetry, zero keystroke logging. See [SECURITY.md](SECURITY.md).

---

## Preview

<table>
  <tr>
    <td align="center" width="56%" rowspan="2">
      <img src="assets/settings-window.png" alt="TopSwitch Settings Window" width="420" />
      <br />
      <sub><strong>Native Settings Window</strong><br />Grouped macOS System Settings layout with live direction previews and independent device toggles</sub>
    </td>
    <td align="center" width="44%">
      <img src="assets/popover-card.png" alt="TopSwitch Menu Bar Popover" width="248" />
      <br />
      <sub><strong>Minimalist Menu Bar Card</strong><br />Clean status glance & one-click toggle</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="44%">
      <img src="assets/onboarding-sheet.png" alt="TopSwitch Accessibility Onboarding" width="300" />
      <br />
      <sub><strong>Drag-to-Authorize Onboarding</strong><br />Auto-cleans stale TCC entries; drag icon straight into System Settings</sub>
    </td>
  </tr>
</table>

---

## Install

### Option 1: Homebrew (Recommended)

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust gotit-zhx/top-switch
brew install --cask topswitch
```

> Note: Homebrew 7+ requires running `brew trust gotit-zhx/top-switch` once before installing from third-party taps (skip this line on older Homebrew versions without `brew trust`). Upgrade anytime with `brew upgrade --cask topswitch`, or uninstall cleanly with `brew uninstall --cask --zap topswitch`. See [HOMEBREW.md](HOMEBREW.md) for details.

### Option 2: Download DMG Installer (GitHub Releases)

1. Download the latest `TopSwitch-x.y.z.dmg` from [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases).
2. Open the DMG and drag `TopSwitch.app` into the `Applications` folder shortcut.
3. Because TopSwitch is open-source and signed with a persistent self-signed certificate (no paid Apple Developer ID notarization), if macOS warns that the app is damaged or cannot be verified, run `xattr -cr /Applications/TopSwitch.app` once in Terminal.

<details>
<summary><strong>Option 3: Build from Source (Command Line Tools only — no full Xcode needed)</strong></summary>

```bash
git clone https://github.com/Gotit-zhx/top-switch.git
cd top-switch
make install
```

</details>

---

## Quick Start

| Action | Gesture / Shortcut |
| --- | --- |
| Switch Left / Right Space | Pointer in top menu bar + Scroll wheel / Two-finger swipe |
| Switch Apps (native `⌘ + Tab`) | Pointer in top menu bar + Hold **`⌥ Option`** & scroll, release `⌥` |
| Cancel / Quit / Hide highlighted app | Press **`Esc`** / **`Q`** / **`H`** while switching |
| Open Preferences anytime | Global shortcut **`⌃⌥⌘ ,`** or re-open `TopSwitch.app` |

---

## Documentation

All documentation lives under [`docs/`](README.md):

- [Documentation Hub](README.md)
- [Detailed User Guide & FAQ (Chinese)](GUIDE.md)
- [Homebrew & Release Guide](HOMEBREW.md)
- [Changelog](CHANGELOG.md)
- [Security & Privacy Policy](SECURITY.md)
- [Contributing & Architecture](CONTRIBUTING.md)

## License

Released under the [MIT License](../LICENSE).
