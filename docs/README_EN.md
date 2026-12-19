<p align="center">
  <img src="assets/app-icon.png" width="88" height="88" alt="TopSwitch app icon">
</p>

<h1 align="center">TopSwitch</h1>

<p align="center">
  Switch Spaces and apps from the menu bar with a mouse or trackpad.
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><img src="https://img.shields.io/github/v/release/Gotit-zhx/top-switch?label=Release&color=0EA5E9&style=flat-square" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B%20%C2%B7%20Universal-475569?style=flat-square" alt="macOS 13+ Apple silicon and Intel">
  <a href="../LICENSE"><img src="https://img.shields.io/badge/License-MIT-16A34A?style=flat-square" alt="MIT License"></a>
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>Download</strong></a> ·
  <a href="#features">Features</a> ·
  <a href="#install--setup">Install</a> ·
  <a href="GUIDE_EN.md">User Guide</a> ·
  <a href="GUIDE_EN.md#faq--troubleshooting">FAQ</a> ·
  <a href="../README.md">中文</a>
</p>

---

## Scroll in the menu bar

Move the pointer anywhere in the menu bar (no need to aim for the icon) and scroll:

- **Switch Spaces** — Use the scroll wheel or a two-finger horizontal swipe to move between adjacent Spaces.
- **Switch apps** — Hold `⌥ Option` and scroll to browse macOS’s native app switcher. Release to confirm or press `Esc` to cancel.
- **Built-in scroll guard** — A scroll gesture that starts inside a window keeps scrolling that window even if the pointer drifts into the menu bar.

<p align="center">
  <img src="assets/demo-space-switch.svg" width="264" alt="Switch Spaces">
  <img src="assets/demo-app-switch.svg" width="264" alt="Switch apps">
  <img src="assets/demo-smart-zone.svg" width="264" alt="Keep scrolling a window">
</p>

## Features

- **Custom triggers** — Swap the Space and app triggers or choose a key to bypass switching. [Settings → Switching](GUIDE_EN.md#settings) shows which trigger a conflict affects.
- **Per-device directions** — Set vertical and horizontal directions independently for your mouse wheel and trackpad, separately for Spaces and apps.
- **Smooth scrolling** — TopSwitch prefers raw wheel movement when available and filters duplicate events from scrolling utilities.
- **Live gesture preview & sensitivity** — Test swipes and tune trigger distance or wheel interval right inside Settings without leaving your desktop.
- **Timed pauses & app exceptions** — Pause for 5–60 minutes during meetings or screen sharing, or automatically disable switching in specific apps.
- **Native, lightweight, and offline** — Respects your existing macOS Space shortcuts; runs 100% locally with zero network traffic or analytics.

<p align="center">
  <a href="assets/settings-window-en.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="assets/settings-window-en-dark.png">
      <img src="assets/settings-window-en.png" width="760" alt="TopSwitch Switching Behavior and per-device direction settings">
    </picture>
  </a>
</p>

<p align="center">
  <sub>Customize trigger keys and scroll directions separately for mouse and trackpad · <a href="GUIDE_EN.md#settings">Explore Settings &amp; Exceptions</a></sub>
</p>

## Install & Setup

Requires **macOS 13 or later** (native on both Apple silicon and Intel Macs).

### Direct download (Recommended)

Download the latest `.dmg` from [**GitHub Releases**](https://github.com/Gotit-zhx/top-switch/releases/latest), drag **TopSwitch** into **Applications**, and open it.

### Homebrew

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust --cask gotit-zhx/top-switch/topswitch
brew install --cask topswitch
```

> If your Homebrew version doesn’t include `brew trust`, skip the second line. For upgrades, uninstalling, and SHA-256 checks, see [Homebrew & Verification (中文)](HOMEBREW.md).

### First launch & permissions

On first launch, follow the welcome window to grant **Accessibility** access in System Settings, then click **Get Started**. See [First-time setup](GUIDE_EN.md#first-time-setup) for step-by-step instructions.

<details>
<summary>macOS says it can’t verify the developer?</summary>

TopSwitch is a free, self-signed open-source app and isn’t notarized through Apple’s paid program. After verifying you downloaded it from [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) (you can also check the matching `.sha256` file), follow [Apple’s official instructions](https://support.apple.com/en-us/102445) under **System Settings → Privacy & Security** to open it.

</details>

> **Privacy**: Accessibility access is used only to detect menu bar scrolling and trigger system switching shortcuts. TopSwitch runs 100% locally with no telemetry or network traffic. See [Security & Privacy (中文)](SECURITY.md).

## Companion App

**TopSwitch** activates the top edge of your screen (the menu bar), while its sibling [**DockFlip**](https://github.com/Gotit-zhx/dock-flip) activates the bottom edge — click the active app’s Dock icon to hide or minimize its windows. Both tools work independently or together.

<p align="center">
  <a href="https://github.com/Gotit-zhx/dock-flip">
    <img src="assets/series-companion.svg" width="760" alt="TopSwitch and DockFlip companion animation">
  </a>
</p>

## Documentation & Support

| Document | What’s inside |
| --- | --- |
| [User Guide](GUIDE_EN.md) | First-time setup, menu bar controls, directions, sensitivity, and app exceptions |
| [FAQ & Troubleshooting](GUIDE_EN.md#faq--troubleshooting) | Common questions, Space switching checks, timed pauses, and smooth-scroll tools |
| [Homebrew & Verification (中文)](HOMEBREW.md) | Installing, upgrading, uninstalling, and SHA-256 verification |
| [Security & Privacy (中文)](SECURITY.md) | Permission scope, input event handling, local data, and vulnerability reporting |
| [Changelog](CHANGELOG.md) | Shortcut conflicts, preference resets, Settings window fixes, and release history |
| [Feedback & Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose) | Ask a question, suggest a feature, or report a bug (also in **Settings → About**) |
| [Contributing (中文)](CONTRIBUTING.md) | Local builds, tests, and release workflow (for developers) |

---

<p align="center">
  <sub><a href="README.md">Docs Index (中文)</a> · <a href="../README.md">中文主页</a> · <a href="https://github.com/Gotit-zhx">@Gotit-zhx</a> · <a href="../LICENSE">MIT License</a></sub>
</p>
