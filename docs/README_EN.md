<p align="center">
  <img src="assets/app-icon.png" width="104" height="104" alt="TopSwitch app icon">
</p>

<h1 align="center">TopSwitch</h1>

<p align="center">
  <strong>Move to the top edge, scroll to switch Spaces or apps.</strong><br>
  Turns the idle macOS menu bar into a one-handed switcher for your mouse wheel and trackpad.
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><img src="https://img.shields.io/github/v/release/Gotit-zhx/top-switch?label=release&color=0EA5E9&style=flat-square" alt="Latest Release"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-334155?style=flat-square" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%26%20Intel-334155?style=flat-square" alt="Apple Silicon and Intel">
  <a href="../LICENSE"><img src="https://img.shields.io/badge/license-MIT-16A34A?style=flat-square" alt="MIT License"></a>
  <img src="https://img.shields.io/badge/Native%20Swift-0%20Dependencies-0284C7?style=flat-square" alt="Native Swift Zero Dependencies">
  <img src="https://img.shields.io/badge/100%25%20local-no%20tracking-0F766E?style=flat-square" alt="100% Local">
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>Download</strong></a> ·
  <a href="#see-how-it-works">See it in action</a> ·
  <a href="#install">Install</a> ·
  <a href="#first-time-setup">First-time setup</a> ·
  <a href="#companion-app">Companion app</a> ·
  <a href="../README.md">简体中文</a>
</p>

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/overview-en-dark.jpg">
  <img src="assets/overview-en-light.jpg" alt="TopSwitch settings window and menu bar popover" width="100%">
</picture>

<br>

---

## Why TopSwitch?

Switching desktops on a Mac trackpad takes a quick swipe — until you plug in an external mouse. Suddenly you’re reaching for `⌃ ← / →`, hunting for Mission Control, or tapping `⌘ Tab` just to jump between two windows.

**TopSwitch** puts the top edge of your screen to work. Push your pointer up anywhere into the menu bar (no need to aim for an icon) and scroll: move smoothly between Spaces, or hold `⌥ Option` and scroll through the native `⌘ Tab` app switcher. It stays out of your way, runs completely offline, and never hijacks normal scrolling inside your windows.

---

## See how it works

Works anywhere across the menu bar, with both a mouse scroll wheel and two-finger trackpad swipes.

<table>
  <tr>
    <td width="50%" align="center">
      <img src="assets/demo-space-switch.svg" alt="Scroll in the menu bar to switch Spaces" width="100%">
      <br>
      <strong>Scroll directly · Switch Spaces</strong><br>
      <sub>Move to the left or right desktop with a flick of the wheel. Stops cleanly at the first or last Space.</sub>
    </td>
    <td width="50%" align="center">
      <img src="assets/demo-app-switch.svg" alt="Hold Option and scroll in the menu bar to switch apps" width="100%">
      <br>
      <strong>Hold <code>⌥ Option</code> + scroll · Switch apps</strong><br>
      <sub>Drives the native macOS <code>⌘ Tab</code> switcher. Release <code>⌥</code> to switch, or press <code>Esc</code> to cancel.</sub>
    </td>
  </tr>
</table>

### No accidental switches while scrolling pages

The first thing most people wonder is: *“Won’t I accidentally switch desktops while scrolling a long webpage?”*

No. TopSwitch checks **where your scroll began**. If you start scrolling inside a window and your cursor drifts up into the menu bar mid-gesture, your scroll stays inside that window. Only a fresh scroll started in the menu bar triggers a switch.

<p align="center">
  <img src="assets/demo-smart-zone.svg" alt="Smart scroll guard demo: scrolling started inside a window never triggers a switch" width="68%">
  <br>
  <sub><strong>Where you start matters:</strong> scrolling a page or zooming a canvas stays untouched; start from the menu bar to switch Spaces.</sub>
</p>

A few thoughtful touches built right in:

- **Clean 6-tab settings with per-axis popovers** — Common Space and App switching controls live together in one tidy **Switching** tab, while horizontal wheel and trackpad inversions tuck neatly into secondary popovers. Swap triggers with one click in **Shortcuts**.
- **Built-in gesture sandbox & steppers** — Fine-tune swipe distance and scroll cooldown with sliders + precision steppers in **Sensitivity**, test them immediately in the preview box, and hit **Undo** anytime.
- **Pause, drag-and-drop exclusions & allowlist mode** — Pause for 5–60 minutes from the menu bar, drag `.app` bundles straight into **App Exceptions**, or toggle **Allowlist Mode** so TopSwitch only runs inside chosen apps.

### Built to stay invisible

- **Nanosecond, zero-allocation hot path** — 99%+ in-window scrolls fast-reject on a dedicated EventTap thread protected by `os_unfair_lock` (`~10 ns/op` menubar hit-test under `-O`, verified with `malloc_logger` **0 heap allocations** in tests).
- **On-demand listeners & self-lockout guard** — The primary tap subscribes only to scroll events (0 wakeups while typing or clicking), interaction taps activate only during `⌘ Tab` scrubbing, and automatic tap restarts are throttled to never lock input.
- **Pure AppKit menu bar card** — Clicking the menu bar icon never spins up SwiftUI; welcome animations and Settings release all layers and views immediately on close.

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

1. **Try gestures first if you like** — First launch opens an animated native welcome window; you can click **Try gestures without granting access** before granting any permissions.
2. **Side-by-side Accessibility setup** — Click **Open System Settings** and TopSwitch docks neatly beside System Settings as a companion guide. Turn on **TopSwitch** (or drag its icon directly into the list).
   - On **macOS 27 or later**, look under **Privacy & Security → Device Control and Data Access**.
   - On **earlier macOS versions**, look under **Privacy & Security → Accessibility**.
3. **Scroll in the menu bar** — Make sure you have at least two Spaces to test desktop switching (or hold `⌥ Option` and scroll to test app switching right away).

<p align="center">
  <img src="assets/onboarding-sheet-en.png" alt="TopSwitch welcome and Accessibility onboarding window" width="440">
</p>

> Press `⌃⌥⌘,` from anywhere to open Settings, or **Option-click** the menu bar icon to jump straight to **Diagnostics** or copy a diagnostic summary.

---

## Quick FAQ

<details>
<summary><strong>Why does it need Accessibility permission? Does it phone home?</strong></summary>

macOS requires Accessibility access to detect scrolling in the menu bar and trigger system Space or app-switcher shortcuts.

TopSwitch runs **100% locally on your Mac**: no internet access, no analytics, no crash reports, and no logging of keystrokes, scroll history, or screen contents. Full details live in [Security & Privacy (中文)](SECURITY.md).

</details>

<details>
<summary><strong>Scrolling in the menu bar isn’t switching Spaces — what should I check?</strong></summary>

Open **Settings → Diagnostics** — it immediately shows the two most common reasons:
1. You only have one desktop Space (open Mission Control and click `+` at the top right to add another).
2. macOS’s Mission Control shortcuts **Move left a space** / **Move right a space** are turned off in **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**. TopSwitch respects your system shortcut choices and never enables them behind your back.

</details>

<details>
<summary><strong>Can I pause it during meetings, remote desktops, or games?</strong></summary>

Yes. Click or right-click the menu bar icon to pause for 5–60 minutes, or choose **Add to Exceptions** for the active app so TopSwitch pauses automatically whenever that app is in front.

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

Questions, feature ideas, or bug reports are always welcome — open them directly below or from **Settings → About** inside the app (GitHub issues are public, so please leave out personal info):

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
