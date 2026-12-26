# Homebrew Installation, Upgrades & Verification

[Overview](../README.md) · [简体中文](zh-Hans/HOMEBREW.md) · [Docs Index](README.md) · [User Guide](GUIDE.md) · [FAQ](FAQ.md) · [Security & Privacy](SECURITY.md)

You can install, upgrade, and uninstall TopSwitch via [Homebrew](https://brew.sh) on **macOS 13+** (Apple Silicon & Intel Universal).

> [!NOTE]
> Prefer not to use Terminal? Download the latest `.dmg` directly from [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) and drag **TopSwitch.app** into **Applications**.

---

## Install

Install in one command from the unified tap [`Gotit-zhx/homebrew-tap`](https://github.com/Gotit-zhx/homebrew-tap) (automatically synced with [Casks/topswitch.rb](../Casks/topswitch.rb)). Using the full name taps the repository automatically and [authorizes only this cask](https://docs.brew.sh/Tap-Trust) on Homebrew 6+, with no separate `brew tap` or `brew trust` step:

```bash
brew install --cask gotit-zhx/tap/topswitch
```

Install both companion utilities (TopSwitch + DockFlip) together:

```bash
brew install --cask gotit-zhx/tap/topswitch gotit-zhx/tap/dockflip
```

> Users who installed from the legacy `gotit-zhx/top-switch` tap can continue running `brew upgrade --cask topswitch`. To migrate to the unified tap, run `brew untap gotit-zhx/top-switch` and reinstall with the one-line command above.

On first launch, follow the [first-time setup guide](GUIDE.md#first-time-setup) to grant Accessibility permission in System Settings.

---

## Upgrade & Uninstall

Check your installed version under **Settings → About**. **Quit TopSwitch before upgrading**, then run:

```bash
brew update
brew upgrade --cask topswitch
```

If you also use [**DockFlip**](https://github.com/Gotit-zhx/dock-flip), quit both apps and upgrade together:

```bash
brew update && brew upgrade --cask dockflip topswitch
```

> Official releases use a persistent signing certificate so macOS preserves Accessibility permission across updates. If macOS ever prompts again (for instance when upgrading from `v1.3.4` or earlier to the unified `v1.3.5+` certificate), confirm `/Applications/TopSwitch.app` is checked in System Settings and toggle the switch off and back on.

### Uninstall

Standard uninstall keeps your preferences (so reinstalling restores your sensitivity, exclusions, and shortcuts):

```bash
brew uninstall --cask topswitch
```

To remove the app **and** all saved preferences (`~/Library/Preferences/com.topswitch.app.plist`):

```bash
brew uninstall --cask --zap topswitch
```

---

## Checksum Verification

TopSwitch is free, self-signed open-source software without paid Apple notarization. When downloading manually, grab both `TopSwitch-X.Y.Z.dmg` and `TopSwitch-X.Y.Z.dmg.sha256` from the same [GitHub Release](https://github.com/Gotit-zhx/top-switch/releases), then verify in your download directory:

```bash
shasum -a 256 -c TopSwitch-X.Y.Z.dmg.sha256
```

An `OK` output confirms the file matches the published release:
- If verification fails—or macOS reports the app is damaged or contains malware—stop immediately, delete the file, and re-verify the download source.
- If macOS shows only “cannot verify developer”, confirm the source and checksum, then allow it under **System Settings → Privacy & Security** per [Apple’s official instructions](https://support.apple.com/en-us/102445).

---

> Looking for maintainer release, signing, and Cask sync procedures? See [Contributing — Maintainer Release Process](CONTRIBUTING.md#maintainer-release-process).
