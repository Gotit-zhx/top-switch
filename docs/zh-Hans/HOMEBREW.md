# TopSwitch 的 Homebrew 安装、升级与校验

[中文主页](README.md) · [English](../HOMEBREW.md) · [文档目录](../README.md) · [使用指南](GUIDE.md) · [常见问题](FAQ.md) · [安全与隐私](SECURITY.md)

如果你习惯用 [Homebrew](https://brew.sh) 管理 Mac 小工具，可以直接通过本仓库的 Cask 安装和更新 TopSwitch。支持 **macOS 13 及以上版本**（Apple Silicon 与 Intel 通用）。

> [!NOTE]
> 不熟悉终端命令的用户，直接去 [最新发布页](https://github.com/Gotit-zhx/top-switch/releases/latest) 下载 `.dmg` 拖进「应用程序」会更简单。

---

## 安装

通过统一源 [`Gotit-zhx/homebrew-tap`](https://github.com/Gotit-zhx/homebrew-tap) 一行安装（源内 Cask 与本仓库 [topswitch.rb](../../Casks/topswitch.rb) 自动同步）。使用完整名称时，Homebrew 会自动接入该源并[仅授权当前 Cask](https://docs.brew.sh/Tap-Trust)，无需手动执行 `brew tap` 或 `brew trust`：

```bash
brew install --cask gotit-zhx/tap/topswitch
```

如果想一次装好上下边缘双工具（TopSwitch + DockFlip）：

```bash
brew install --cask gotit-zhx/tap/topswitch gotit-zhx/tap/dockflip
```

> 此前通过旧源 `gotit-zhx/top-switch` 安装的用户可继续正常 `brew upgrade --cask topswitch`；如需切换至统一源，可执行 `brew untap gotit-zhx/top-switch` 后用上方一行命令安装。

首次打开时，按[欢迎窗口引导](GUIDE.md#第一次使用)在系统设置中开启 TopSwitch 的辅助功能开关，即可开始使用。

---

## 升级与卸载

打开「设置 → 关于」可查看当前版本。**升级前请先退出正在运行的 TopSwitch**，然后执行：

```bash
brew update
brew upgrade --cask topswitch
```

如果同时安装了同系列的 [**DockFlip**](https://github.com/Gotit-zhx/dock-flip)，退出两个应用后可以一起更新：

```bash
brew update && brew upgrade --cask dockflip topswitch
```

> 正式版沿用固定的项目签名身份。如果升级后 macOS 再次提示授权，请确认系统设置中勾选的是「应用程序」里的版本，重新开关一次权限即可。

### 卸载

普通卸载会保留偏好设置（重装后无需重新配置）：

```bash
brew uninstall --cask topswitch
```

如果确定要连同快捷键、应用例外和临时暂停记录等全部本地设置一并清除，运行：

```bash
brew uninstall --cask --zap topswitch
```

---

## 安装包校验

TopSwitch 的发布包使用项目自签名证书，未购买 Apple 付费公证。手动下载安装时，建议从[同一版本的发布页](https://github.com/Gotit-zhx/top-switch/releases)一并下载 `.dmg` 和同名 `.dmg.sha256` 文件，在下载目录运行校验命令（将 `X.Y.Z` 替换为实际版本号）：

```bash
shasum -a 256 -c TopSwitch-X.Y.Z.dmg.sha256
```

输出 `OK` 说明文件与官方发布完全一致：
- 若校验失败，或 macOS 明确提示「应用已损坏 / 有危害」，请立即停止安装并删除文件，重新核对下载来源。
- 若仅提示「无法验证开发者」，确认来源和校验无误后，参考 [Apple 关于安全打开应用的说明](https://support.apple.com/zh-cn/102445) 在「系统设置 → 隐私与安全性」中允许打开即可。

---

> 面向仓库维护者的发版、签名与 Cask 更新流程，请参阅 [Contributing — Maintainer Release Process](../CONTRIBUTING.md#maintainer-release-process)。
