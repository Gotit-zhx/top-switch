<p align="center">
  <img src="docs/assets/app-icon.png" width="84" height="84" alt="TopSwitch app icon">
</p>

<h1 align="center">TopSwitch</h1>

<p align="center">
  Scroll anywhere on the macOS menu bar to switch Spaces and native <code>⌘Tab</code> apps.
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><img src="https://img.shields.io/github/v/release/Gotit-zhx/top-switch?label=Release&color=0EA5E9&style=flat-square" alt="Latest release"></a>
  <a href="https://github.com/Gotit-zhx/top-switch/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/Gotit-zhx/top-switch/ci.yml?branch=main&label=CI&style=flat-square" alt="CI status"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B%20%C2%B7%20Universal-475569?style=flat-square" alt="macOS 13+ Apple Silicon & Intel">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-16A34A?style=flat-square" alt="MIT License"></a>
</p>

<p align="center">
  <a href="https://gotit-zhx.github.io/top-switch/"><strong>Website</strong></a> ·
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>Download</strong></a> ·
  <a href="https://gotit-zhx.github.io/top-switch/compare/">Compare</a> ·
  <a href="docs/GUIDE.md">Guide</a> ·
  <a href="docs/FAQ.md">FAQ</a> ·
  <a href="docs/zh-Hans/README.md">简体中文</a>
</p>

---

TopSwitch is a free, native Swift utility for **macOS 13+** (Apple Silicon & Intel) that turns the entire top menu bar into a smooth mouse and trackpad switcher — no aiming at a tiny status icon, and no replacing the system menu bar. Zero external dependencies, 100% offline, and MIT open source.

<p align="center">
  <img src="docs/assets/demo-space-switch.svg" width="264" alt="Switch Spaces from the menu bar">
  <img src="docs/assets/demo-app-switch.svg" width="264" alt="Drive native Command+Tab app switcher">
  <img src="docs/assets/demo-smart-zone.svg" width="264" alt="Built-in window scroll guard">
</p>

## Highlights

- **Full-width menu bar gestures** — Scroll anywhere across the top bar to switch Spaces, or hold `⌥ Option` + scroll to drive macOS’s native `⌘Tab` switcher (`Esc` cancels, release confirms).
- **Built-in scroll guard** — Scrolling that starts inside a window stays inside that window even if your pointer drifts up into the menu bar.
- **Mos & LinearMouse friendly** — Independent mouse/trackpad directions for Spaces and apps; prefers raw wheel deltas and deduplicates forwarded smooth-scroll events.
- **Live tuning & diagnostics** — Practice gestures in place (`22 pt` / `250 ms` defaults), pause for 5–60 minutes, set per-app exceptions, and check every display’s shortcuts.
- **Private & offline** — Respects your existing Mission Control shortcuts; persistent signing keeps Accessibility permissions intact across updates with zero telemetry.

<p align="center">
  <a href="docs/assets/settings-window-en.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/assets/settings-window-en-dark.png">
      <img src="docs/assets/settings-window-en.png" width="740" alt="TopSwitch Switching Behavior settings">
    </picture>
  </a>
</p>

## Install

Requires **macOS 13+** (Apple Silicon & Intel Universal).

**Homebrew**

```bash
brew install --cask gotit-zhx/tap/topswitch
```

**Direct download** — Grab the latest `.dmg` from [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest), drag **TopSwitch.app** to **Applications**, and grant **Accessibility** when prompted.

<details>
<summary>First launch shows “unidentified developer”?</summary>

TopSwitch is a free, self-signed open-source app without paid Apple notarization. After confirming the release source (or checking the `.sha256` file in [Releases](https://github.com/Gotit-zhx/top-switch/releases/latest)), allow it under **System Settings → Privacy & Security** per [Apple’s instructions](https://support.apple.com/en-us/102445).

</details>

## Companion

**TopSwitch** activates the top edge (the menu bar). Its independent sibling [**DockFlip**](https://github.com/Gotit-zhx/dock-flip) ([Website](https://gotit-zhx.github.io/dock-flip/)) activates the bottom edge — click the active Dock icon to hide or minimize windows, and right-click Mission Control previews to close.

<p align="center">
  <a href="https://gotit-zhx.github.io/dock-flip/">
    <img src="docs/assets/series-companion.svg" width="740" alt="TopSwitch and DockFlip companion suite">
  </a>
</p>

---

<p align="center">
  <a href="https://gotit-zhx.github.io/top-switch/">Website</a> ·
  <a href="https://gotit-zhx.github.io/top-switch/compare/">Compare</a> ·
  <a href="docs/GUIDE.md">User Guide</a> ·
  <a href="docs/FAQ.md">FAQ</a> ·
  <a href="docs/HOMEBREW.md">Homebrew &amp; SHA-256</a> ·
  <a href="docs/SECURITY.md">Security</a> ·
  <a href="docs/CHANGELOG.md">Changelog</a> ·
  <a href="https://github.com/Gotit-zhx/top-switch/issues/new/choose">Issues</a>
</p>

<p align="center">
  <sub><a href="docs/zh-Hans/README.md">简体中文</a> · <a href="docs/README.md">Docs</a> · <a href="docs/CONTRIBUTING.md">Contributing</a> · <a href="llms.txt">llms.txt</a> · <a href="CITATION.cff">Cite</a> · <a href="https://github.com/Gotit-zhx">@Gotit-zhx</a> · <a href="LICENSE">MIT</a></sub>
</p>
