<p align="center">
  <img src="docs/assets/app-icon.png" width="88" height="88" alt="TopSwitch macOS app icon">
</p>

<h1 align="center">TopSwitch</h1>

<p align="center">
  <strong>Scroll anywhere on the macOS menu bar with a mouse or trackpad to switch Spaces and native <code>⌘Tab</code> apps.</strong>
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><img src="https://img.shields.io/github/v/release/Gotit-zhx/top-switch?label=Release&color=0EA5E9&style=flat-square" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B%20%C2%B7%20Universal-475569?style=flat-square" alt="macOS 13+ Apple Silicon and Intel">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-16A34A?style=flat-square" alt="MIT License"></a>
  <a href="https://gotit-zhx.github.io/top-switch/"><img src="https://img.shields.io/badge/Website-gotit--zhx.github.io-0284C7?style=flat-square" alt="Official Website"></a>
</p>

<p align="center">
  <a href="https://gotit-zhx.github.io/top-switch/"><strong>Website</strong></a> ·
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>Download</strong></a> ·
  <a href="#features">Features</a> ·
  <a href="#comparison">Compare</a> ·
  <a href="#install--setup">Install</a> ·
  <a href="docs/GUIDE_EN.md">User Guide</a> ·
  <a href="docs/FAQ_EN.md">FAQ</a> ·
  <a href="docs/README_ZH.md">简体中文</a>
</p>

---

> **What is TopSwitch?** TopSwitch is a free, MIT-licensed native Swift utility for **macOS 13+** (Apple Silicon & Intel) that lets you scroll **anywhere across the entire top macOS menu bar** with a mouse wheel or trackpad to **switch Spaces (virtual desktops)** or drive the **native `⌘Tab` app switcher**—bringing Linux GNOME/KDE top-bar scroll switching to Mac without aiming for a small icon or replacing the menu bar. It ships as a **4.6 MB** Universal DMG with **zero external Swift dependencies**, **zero network requests**, and **zero telemetry**.

| Requirement | Installer | Dependencies | Default Sensitivity | Privacy | License |
| --- | --- | --- | --- | --- | --- |
| macOS 13+ (Ventura – Tahoe) · Apple Silicon & Intel | 4.6 MB Universal DMG | 0 external Swift packages | 22 pt trackpad · 250 ms wheel | 100% offline · 0 telemetry | Free · MIT |

## Scroll Anywhere on the Menu Bar

Move your pointer anywhere onto the top menu bar (no aiming at a status icon; works with auto-hidden menu bars and full-screen apps too) and scroll:

- **Switch Spaces** — Roll your mouse wheel or swipe with two fingers horizontally to move smoothly between adjacent macOS virtual desktops.
- **Switch Apps (`⌘Tab`)** — Hold `⌥ Option` (customizable) and scroll to browse macOS’s native app switcher. Release to confirm or press `Esc` to cancel.
- **Built-In Scroll Guard** — A scroll gesture that starts inside a window keeps scrolling that window even if your cursor drifts upward into the menu bar.

<p align="center">
  <img src="docs/assets/demo-space-switch.svg" width="264" alt="TopSwitch switch macOS Spaces from the menu bar animation">
  <img src="docs/assets/demo-app-switch.svg" width="264" alt="TopSwitch native Command+Tab app switching animation">
  <img src="docs/assets/demo-smart-zone.svg" width="264" alt="TopSwitch window scroll guard animation">
</p>

## Features

- **Custom triggers & conflict alerts** — Swap Space and App triggers in one click, configure a temporary **Bypass Switching** key, and see clear inline conflict notices in [Settings → Switching](docs/GUIDE_EN.md#settings).
- **Independent mouse & trackpad directions** — Invert vertical and horizontal scroll directions separately for your mouse wheel and trackpad, independently for Spaces and apps.
- **Mos & LinearMouse smooth-scroll ready** — Reads events across HID and login-session layers, prefers raw wheel deltas on stepped mice, and deduplicates forwarded events from scrolling utilities.
- **Live gesture preview & sensitivity tuning** — Practice gestures directly inside Settings without leaving your desktop, adjusting trackpad trigger distance (`22 pt` default) and wheel interval (`250 ms` default).
- **Timed pauses, app exceptions & diagnostics** — Pause for **5–60 minutes** during meetings or screen sharing, exclude (or allowlist) specific apps, and inspect every display’s Spaces and system shortcuts with built-in **Diagnostics**.
- **Native, persistent-signed & 100% offline** — Respects your existing macOS Mission Control shortcuts without modifying system settings; `0` external packages, `0` network traffic, and `0` input history stored.

<p align="center">
  <a href="docs/assets/settings-window-en.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/assets/settings-window-en-dark.png">
      <img src="docs/assets/settings-window-en.png" width="760" alt="TopSwitch Switching Behavior and per-device direction settings">
    </picture>
  </a>
</p>

<p align="center">
  <sub>Customize trigger keys and scroll directions separately for mouse and trackpad · <a href="docs/GUIDE_EN.md#settings">Explore Settings &amp; Exceptions</a></sub>
</p>

## Comparison

Looking for a free, open-source macOS tool to switch Spaces and apps by scrolling on the top menu bar?

| Tool | Price & License | Trigger Zone | Spaces & Native `⌘Tab` Apps | Window Scroll Guard | Mos / LinearMouse Raw Delta |
| --- | --- | --- | --- | --- | --- |
| **TopSwitch** | **Free · MIT Open Source** | **Entire top menu bar** | **Both (Spaces + `⌘Tab`)** | **Yes (built-in)** | **Yes (raw delta + dedupe)** |
| macOS Native | Built-in | Keyboard / 3–4 finger swipe | Separate shortcuts | N/A | N/A |
| WhichSpace | Free · MIT Open Source | Single Space-number icon | Spaces only | Icon-bounded | Standard scroll |
| Scroll Wheel Mission Control | Free · Open Source | Middle-click + scroll | Spaces / Mission Control | Button-gated | Basic |
| BetterTouchTool | Paid (closed) | Manual trigger setup | Manual setup | Manual rules | Custom config |
| SketchyBar | Free · GPL-3.0 | Replaces system menu bar | Shell scripting required | Custom script | Custom script |

> Read the full side-by-side breakdown and recommendations on the [TopSwitch Comparison Page](https://gotit-zhx.github.io/top-switch/compare/).

## Install & Setup

Requires **macOS 13 or later** (native Universal Binary for Apple Silicon & Intel Macs).

### Direct download (Recommended)

Download the latest `.dmg` from [**GitHub Releases**](https://github.com/Gotit-zhx/top-switch/releases/latest), drag **TopSwitch.app** into **Applications**, and open it.

### Homebrew Cask

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust --cask gotit-zhx/top-switch/topswitch
brew install --cask topswitch
```

> Skip `brew trust` if your Homebrew version does not include it. For upgrades, uninstalling (`--zap`), and SHA-256 verification, see [Homebrew & Verification](docs/HOMEBREW.md).

### First launch & Accessibility permission

On first launch, follow the welcome window to grant **Accessibility** access in **System Settings → Privacy & Security** (**Device Control and Data Access** on macOS 27+), then click **Get Started**. See [First-time setup](docs/GUIDE_EN.md#first-time-setup) for step-by-step instructions.

<details>
<summary>macOS says it can’t verify the developer?</summary>

TopSwitch is a free, self-signed open-source app and is not notarized through Apple’s paid program. After confirming you downloaded it from [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) (and optionally verifying the `.sha256` file), follow [Apple’s official instructions](https://support.apple.com/en-us/102445) under **System Settings → Privacy & Security** to allow opening it.

</details>

> **Privacy**: Accessibility access is used only to detect menu bar scrolling and trigger system Space or app switching shortcuts. TopSwitch runs 100% locally with zero network requests and zero analytics. See [Security & Privacy](docs/SECURITY.md).

## Companion App

**TopSwitch** activates the top edge of your screen (the menu bar), while its independent sibling [**DockFlip**](https://github.com/Gotit-zhx/dock-flip) ([Website](https://gotit-zhx.github.io/dock-flip/)) activates the bottom edge — click the active app’s Dock icon to hide, minimize, or Smart Minimize windows, and right-click Mission Control previews to close. Use either tool standalone or pair both together.

<p align="center">
  <a href="https://gotit-zhx.github.io/dock-flip/">
    <img src="docs/assets/series-companion.svg" width="760" alt="TopSwitch top menu bar and DockFlip bottom Dock companion animation">
  </a>
</p>

## Documentation & Resources

| Resource | What’s inside |
| --- | --- |
| [Official Website](https://gotit-zhx.github.io/top-switch/) ([中文官网](https://gotit-zhx.github.io/top-switch/zh/)) | Bilingual landing page, comparison matrix, structured FAQ, [Changelog](https://gotit-zhx.github.io/top-switch/changelog/) ([Atom](https://gotit-zhx.github.io/top-switch/feed.xml)), and direct download |
| [Workflow Guides](https://gotit-zhx.github.io/top-switch/guides/linux-top-bar-scroll-macos/) | [Linux GNOME/KDE Top-Bar Scroll on Mac](https://gotit-zhx.github.io/top-switch/guides/linux-top-bar-scroll-macos/) · [External Mouse, Mos & LinearMouse Guide](https://gotit-zhx.github.io/top-switch/guides/mos-linearmouse-spaces-scrolling/) |
| [User Guide (English)](docs/GUIDE_EN.md) · [使用指南（中文）](docs/GUIDE.md) | First-time setup, menu bar controls, directions, sensitivity, and app exceptions |
| [FAQ & Troubleshooting (English)](docs/FAQ_EN.md) · [常见问题（中文）](docs/FAQ.md) | Space switching diagnostics, Mos/LinearMouse tips, trigger conflicts, and timed pauses |
| [Homebrew & SHA-256 Verification](docs/HOMEBREW.md) | Installing, upgrading, uninstalling, and verifying `.dmg` checksums |
| [Security & Privacy](docs/SECURITY.md) | Permission scope, input event handling, local data, source audit map, and vulnerability reporting |
| [Changelog](docs/CHANGELOG.md) | Release history, shortcut conflict handling, and performance improvements |
| [AI & LLM Index (`llms.txt`)](llms.txt) · [Full Reference (`llms-full.txt`)](llms-full.txt) | Machine-readable specifications and documentation for AI assistants and search agents |
| [Feedback & Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose) | Ask a question, suggest a feature, or report a bug (also in **Settings → About**) |
| [Contributing](docs/CONTRIBUTING.md) | Local builds, tests, and release workflow (for developers) |

---

<p align="center">
  <sub><a href="https://gotit-zhx.github.io/top-switch/">Website</a> · <a href="docs/README_ZH.md">简体中文主页</a> · <a href="docs/README.md">Docs Index</a> · <a href="CITATION.cff">Cite</a> · <a href="https://github.com/Gotit-zhx">@Gotit-zhx</a> · <a href="LICENSE">MIT License</a></sub>
</p>
