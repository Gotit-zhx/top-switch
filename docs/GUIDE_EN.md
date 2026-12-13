# TopSwitch user guide

[Overview](README_EN.md) · [Install](#install) · [First launch](#first-time-setup) · [Menu bar](#menu-bar-controls) · [Settings](#settings) · [FAQ](#quick-faq) · [Feedback](#feedback) · [中文](GUIDE.md)

## Install

Requires **macOS 13 or later** (native on both Apple Silicon and Intel Macs).

### Direct download

1. Download the latest `.dmg` file from [**Releases**](https://github.com/Gotit-zhx/top-switch/releases/latest).
2. Double-click the DMG and drag **TopSwitch** into your **Applications** folder.
3. Open TopSwitch from Applications or Spotlight.

<details>
<summary><strong>macOS says it can’t verify the developer?</strong></summary>

TopSwitch is a free, self-signed open-source app and isn’t notarized through Apple’s paid program, so macOS may pause the first time you open it.

- Make sure you downloaded it from this repository’s [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) (you can also check the matching `.sha256` file).
- To allow it once, follow [Apple’s official instructions](https://support.apple.com/en-us/102445) under **System Settings → Privacy & Security**.
- If macOS ever warns that the file is damaged or harmful, stop and delete it instead of opening it.

</details>

### Homebrew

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

## Settings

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

---

## Quick FAQ

<details>
<summary><strong>Why does it need Accessibility access? What data does it collect?</strong></summary>

macOS requires Accessibility access to detect scrolling in the menu bar and trigger system Space or app-switcher shortcuts.

TopSwitch runs locally without analytics or automatic crash reporting. It doesn’t record keystrokes, scroll history, or screen contents. For details, see [Security & Privacy (中文)](SECURITY.md).

</details>

<details>
<summary><strong>Scrolling in the menu bar isn’t switching Spaces — what should I check?</strong></summary>

Open **Settings → General → Diagnostics** to check the current display and system shortcuts. Press `⌘R` to refresh or `⌘[` to go back.

1. If you have only one desktop, open Mission Control and click `+` at the top right to add another.
2. In **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**, check that **Move left a space** and **Move right a space** are enabled and use different shortcuts.

</details>

<details>
<summary><strong>Can I pause it during meetings, remote desktops, or games?</strong></summary>

Right-click the menu bar icon and choose **Pause for** to pause for 5, 15, 30, or 60 minutes. To pause in a specific app, bring it to the front and right-click the menu bar icon. In the default mode, choose **Add … to exceptions**. If you use **Only use in listed apps**, choose **Stop switching in …** to remove that app. An empty list in this mode pauses switching everywhere.

</details>

---

## Feedback

You can also submit feedback from [**Settings → About**](assets/about-en.png). GitHub issues are public. Please leave out personal information.

- [Ask a question](https://github.com/Gotit-zhx/top-switch/issues/new?template=question.md) · [Suggest a feature](https://github.com/Gotit-zhx/top-switch/issues/new?template=feature_request.md) · [Report a bug](https://github.com/Gotit-zhx/top-switch/issues/new?template=bug_report.md) · [Browse issues](https://github.com/Gotit-zhx/top-switch/issues)

## Related links

[**DockFlip**](https://github.com/Gotit-zhx/dock-flip) lets you click a Dock icon to hide the active app or minimize its windows. Both apps work independently. [Download DockFlip](https://github.com/Gotit-zhx/dock-flip/releases/latest) · [See both apps](assets/series-companion.svg)

More documentation in Chinese is available in the [docs index](README.md), including [security and privacy](SECURITY.md), the [changelog](CHANGELOG.md) and the [contributing guide](CONTRIBUTING.md).

---

[@Gotit-zhx](https://github.com/Gotit-zhx) · [MIT License](../LICENSE)
