# TopSwitch 的 Homebrew 安装、升级与校验

[中文主页](README.md) · [English](../HOMEBREW.md) · [文档目录](../README.md) · [使用指南](GUIDE.md) · [常见问题](FAQ.md) · [安全与隐私](SECURITY.md)

可通过 [Homebrew](https://brew.sh) 在 **macOS 13+**（Apple Silicon 与 Intel 通用）上安装、升级或卸载 TopSwitch。

> [!NOTE]
> 不熟悉终端命令的用户，可直接从 [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) 下载 `.dmg` 并拖入「应用程序」。

---

## 安装

通过统一源 [`Gotit-zhx/homebrew-tap`](https://github.com/Gotit-zhx/homebrew-tap) 一行安装（与本仓 [Casks/topswitch.rb](../../Casks/topswitch.rb) 同步）。使用完整名称时，Homebrew 会自动接入该源并在 Homebrew 6+ 上[仅授权当前 Cask](https://docs.brew.sh/Tap-Trust)，无需单独执行 `brew tap` 或 `brew trust`：

```bash
brew install --cask gotit-zhx/tap/topswitch
```

同时安装同系列两款工具（TopSwitch 与 DockFlip）：

```bash
brew install --cask gotit-zhx/tap/topswitch gotit-zhx/tap/dockflip
```

> 此前通过旧源 `gotit-zhx/top-switch` 安装的用户可继续运行 `brew upgrade --cask topswitch`。如需切至统一源，执行 `brew untap gotit-zhx/top-switch` 后按上方命令重新安装。

首次打开时，按[首次使用](GUIDE.md#首次使用)指引在系统设置中开启辅助功能权限。

---

## 升级与卸载

在「设置 → 关于」可查看当前版本。**升级前请先退出 TopSwitch**，然后执行：

```bash
brew update
brew upgrade --cask topswitch
```

如同时安装了 [**DockFlip**](https://github.com/Gotit-zhx/dock-flip)，退出两个应用后可一并升级：

```bash
brew update && brew upgrade --cask dockflip topswitch
```

> 正式版本沿用持久签名证书，通常可在升级后保留辅助功能权限。若从 `v1.3.4` 及更早版本升级至 `v1.3.5+`（与 DockFlip 统一签名证书），在系统设置中对 `/Applications/TopSwitch.app` 重新开启一次权限即可，后续升级自动保留。

### 卸载

普通卸载会移除应用并保留偏好设置：

```bash
brew uninstall --cask topswitch
```

如需同时删除应用与本地偏好文件（`~/Library/Preferences/com.topswitch.app.plist`）：

```bash
brew uninstall --cask --zap topswitch
```

---

## 安装包校验

TopSwitch 使用项目自签名证书发布，未经 Apple 公证。手动下载时，从同一 [GitHub Release](https://github.com/Gotit-zhx/top-switch/releases) 同时下载 `TopSwitch-X.Y.Z.dmg` 与 `TopSwitch-X.Y.Z.dmg.sha256`，在下载目录运行：

```bash
shasum -a 256 -c TopSwitch-X.Y.Z.dmg.sha256
```

输出 `OK` 表示安装包与发布文件一致：
- 若校验失败，或 macOS 提示文件已损坏或存在风险，请停止安装并删除文件，重新核对下载来源。
- 若仅提示「无法验证开发者」，确认来源和校验结果无误后，按 [Apple 官方说明](https://support.apple.com/zh-cn/102445)在「系统设置 → 隐私与安全性」中允许打开。

---

> 维护者发版、签名与 Cask 更新流程见 [Contributing — Maintainer Release Process](../CONTRIBUTING.md#maintainer-release-process)。
