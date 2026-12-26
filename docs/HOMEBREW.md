# Homebrew Installation, Upgrades, and Verification

[Overview](../README.md) · [简体中文](zh-Hans/HOMEBREW.md) · [Docs Index](README.md) · [User Guide](GUIDE.md) · [FAQ](FAQ.md) · [Security & Privacy](SECURITY.md)

TopSwitch can be installed, upgraded, and uninstalled via [Homebrew](https://brew.sh) on **macOS 13+** (Apple Silicon and Intel Universal).

> [!NOTE]
> If you prefer not to use Terminal, download the latest `.dmg` from [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) and drag **TopSwitch.app** into **Applications**.

---

## Install

Install in one command from [`Gotit-zhx/homebrew-tap`](https://github.com/Gotit-zhx/homebrew-tap) (synced with [Casks/topswitch.rb](../Casks/topswitch.rb)). Using the full cask name taps the repository automatically and [authorizes only this cask](https://docs.brew.sh/Tap-Trust) on Homebrew 6+, with no separate `brew tap` or `brew trust` step:

```bash
brew install --cask gotit-zhx/tap/topswitch
```

Install both companion apps (TopSwitch and DockFlip) together:

```bash
brew install --cask gotit-zhx/tap/topswitch gotit-zhx/tap/dockflip
```

> Users who installed from the legacy `gotit-zhx/top-switch` tap can continue running `brew upgrade --cask topswitch`. To switch to the unified tap, run `brew untap gotit-zhx/top-switch` and reinstall with the command above.

On first launch, follow [First-time setup](GUIDE.md#first-time-setup) to grant Accessibility permission in System Settings.

---

## Upgrade and uninstall

Check the installed version in **Settings → About**. **Quit TopSwitch before upgrading**, then run:

```bash
brew update
brew upgrade --cask topswitch
```

If you also use [**DockFlip**](https://github.com/Gotit-zhx/dock-flip), quit both apps and upgrade them together:

```bash
brew update && brew upgrade --cask dockflip topswitch
```

> Official releases use a persistent signing certificate so macOS keeps Accessibility permission across updates. When upgrading from `v1.3.4` or earlier to `v1.3.5+` (which unified the signing certificate with DockFlip), re-enable `/Applications/TopSwitch.app` once in System Settings; subsequent updates keep permissions automatically.

### Uninstall

Standard uninstall removes the app while keeping saved preferences:

```bash
brew uninstall --cask topswitch
```

To remove the app and its local preferences (`~/Library/Preferences/com.topswitch.app.plist`):

```bash
brew uninstall --cask --zap topswitch
```

---

## Checksum verification

TopSwitch releases are signed with a project self-signing certificate and are not notarized by Apple. When downloading manually, download both `TopSwitch-X.Y.Z.dmg` and `TopSwitch-X.Y.Z.dmg.sha256` from the same [GitHub Release](https://github.com/Gotit-zhx/top-switch/releases), then run in your download directory:

```bash
shasum -a 256 -c TopSwitch-X.Y.Z.dmg.sha256
```

An `OK` output confirms the image matches the published release:
- If verification fails, or macOS reports the file is damaged or harmful, stop immediately, delete the file, and re-check the download source.
- If macOS reports only “cannot verify developer”, confirm the source and checksum, then allow it under **System Settings → Privacy & Security** per [Apple’s instructions](https://support.apple.com/en-us/102445).

---

> For maintainer release, signing, and Cask sync procedures, see [Contributing — Maintainer Release Process](CONTRIBUTING.md#maintainer-release-process).
