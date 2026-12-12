<p align="center">
  <img src="assets/app-icon.png" width="96" height="96" alt="">
</p>
<h1 align="center">TopSwitch</h1>
<p align="center">
  <strong>Scroll in the menu bar to switch Spaces or apps.</strong><br>
  <sub>macOS 13+ &nbsp; · &nbsp; Apple Silicon &amp; Intel &nbsp; · &nbsp; <a href="../LICENSE">MIT</a> &nbsp; · &nbsp; <a href="../README.md">简体中文</a></sub>
</p>
<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>Download</strong></a> ·
  <a href="#install">Homebrew</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#help-and-feedback">Feedback</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/overview-en-dark.jpg">
  <img src="assets/overview-en-light.jpg" alt="TopSwitch’s mouse and trackpad settings and menu bar controls" width="100%">
</picture>

## Start at the top of the screen

Scroll anywhere in the menu bar. There’s no need to aim for an icon. Scrolling that starts inside a window stays there.

| Default gesture | Result |
| --- | --- |
| Turn the scroll wheel or swipe with two fingers | Move to the adjacent Space. Stop at the first or last Space. |
| Hold `⌥ Option` and scroll | Select an app in the native `⌘ Tab` switcher. Release to confirm. |
| Press `Esc` while choosing an app | Cancel and stay in the current app. |

Try gestures in **Sensitivity** and undo adjustments as you go. For remote desktops, add an exception for the client or pause switching from the menu bar.

<details>
<summary>See the gestures in action</summary>

<p align="center">
  <img src="assets/demo-space-switch.svg" width="48%" alt="Switch Spaces">
  <img src="assets/demo-app-switch.svg" width="48%" alt="Switch Apps">
</p>
</details>

## Install

**Homebrew** · Review the [cask](../Casks/topswitch.rb) before trusting it. Skip the second line if your version of Homebrew lacks `brew trust`.

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust --cask gotit-zhx/top-switch/topswitch
brew install --cask topswitch
```

**Manual install** · Download the DMG from [Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) and drag `TopSwitch.app` to Applications. The app is self-signed and has not been notarized by Apple. Verify the DMG against the SHA-256 file in the same release. If macOS reports damage or malware, stop and follow [Apple’s guidance](https://support.apple.com/en-us/102445).

## Quick start

1. Open TopSwitch from Applications. You can try gestures before granting access.
2. Click **Open System Settings** and enable Accessibility so TopSwitch can detect menu bar scrolling and trigger system shortcuts. On macOS 27 or later, look under **Device Control and Data Access**.
3. Try scrolling in the menu bar. You need at least two Spaces to switch desktops. Press `⌃⌥⌘,` and open **Diagnostics** to check Spaces and system shortcuts.

## Help and feedback

[Ask a question](https://github.com/Gotit-zhx/top-switch/issues/new?template=question.md) · [Suggest a feature](https://github.com/Gotit-zhx/top-switch/issues/new?template=feature_request.md) · [Report a bug](https://github.com/Gotit-zhx/top-switch/issues/new?template=bug_report.md) · [Browse issues](https://github.com/Gotit-zhx/top-switch/issues)

You can also open the three feedback forms from **Settings → About**. TopSwitch processes input locally. Links open GitHub in your browser only when selected. Issues are public, so leave out personal details.

[Guide (中文)](GUIDE.md) · [Homebrew](HOMEBREW.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Documentation](README.md) · [Native UI](qa/native-appearance.md)

---

**[DockFlip](https://github.com/Gotit-zhx/dock-flip)** · Click the active app’s Dock icon to hide it or minimize its windows.

<sub>By <a href="https://github.com/Gotit-zhx">@Gotit-zhx</a> &nbsp;·&nbsp; <a href="../LICENSE">MIT License</a></sub>
