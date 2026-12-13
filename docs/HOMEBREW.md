# TopSwitch 的 Homebrew 安装、升级与校验

[返回项目主页](../README.md) · [使用指南](GUIDE.md) · [安全与隐私](SECURITY.md) · [参与贡献](CONTRIBUTING.md)

如果你平时习惯用 [Homebrew](https://brew.sh) 管理 Mac 上的小工具，可以直接通过本仓库的 Cask 安装和升级 TopSwitch，支持 **macOS 13 及以上版本**（Apple Silicon 与 Intel 通用）。

> [!NOTE]
> 如果你不太熟悉终端命令，直接去 [最新发布页](https://github.com/Gotit-zhx/top-switch/releases/latest) 下载 `.dmg` 拖进「应用程序」会更省事。

---

## 安装

下面的命令会从本仓库读取 [topswitch Cask](../Casks/topswitch.rb)。建议先确认仓库地址无误，再通过 `brew trust` [仅授权这一个 Cask](https://docs.brew.sh/Tap-Trust)（如果本机 Homebrew 版本较旧、不支持 `brew trust`，跳过第二行即可）：

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust --cask gotit-zhx/top-switch/topswitch
brew install --cask topswitch
```

首次打开时，在[欢迎窗口](GUIDE.md#第一次使用)点「前往系统设置授权」，再在列表中打开 TopSwitch 的开关。授权后才能使用菜单栏和设置。未授权时关闭欢迎窗口会退出应用。

---

## 升级与卸载

想知道当前装的是哪一版，打开「设置 → 关于」就能看到。**升级前请先退出正在运行的 TopSwitch**，再执行：

```bash
brew update
brew upgrade --cask topswitch
```

如果同时装了同系列的 [**DockFlip**](https://github.com/Gotit-zhx/dock-flip)，退出两个软件后可以一条命令一起更新：

```bash
brew update && brew upgrade --cask dockflip topswitch
```

> 正式版一直沿用项目的固定签名身份；如果某次升级后 macOS 再次提示需要授权，确认系统设置里勾选的是「应用程序」里的版本，重新开关一次即可。

需要卸载时，普通卸载会为你保留偏好设置（以后重装不用重配）：

```bash
brew uninstall --cask topswitch

# 如果确定要连同快捷键、应用例外和临时暂停记录等所有本地设置一并清除，改用下面这行：
# brew uninstall --cask --zap topswitch
```

---

## 安装包校验

TopSwitch 的发布包使用项目自签名证书，没有购买 Apple 付费公证。手动下载安装时，建议从[同一版本的发布页](https://github.com/Gotit-zhx/top-switch/releases)一并下载 `.dmg` 和同名 `.dmg.sha256` 文件，在下载目录跑一下校验命令（把 `X.Y.Z` 换成实际版本号）：

```bash
shasum -a 256 -c TopSwitch-X.Y.Z.dmg.sha256
```

看到 `OK` 就说明安装包和发布记录完全一致。
- 如果校验不通过，或 macOS 明确提示「应用已损坏 / 有危害」，请立刻停止安装，删掉文件并重新核对来源。
- 如果只是提示「无法验证开发者」，在确认来源和校验无误后，参考 [Apple 关于安全打开应用的说明](https://support.apple.com/zh-cn/102445) 允许打开即可。

---

## 维护者发版

> 以下内容面向仓库维护者，记录正式发版与本地打包验证流程。

1. 在 [Info.plist](../Resources/Info.plist) 中更新 `CFBundleShortVersionString` 并递增 `CFBundleVersion`，在[更新日志](CHANGELOG.md)中用 `## [X.Y.Z] - YYYY-MM-DD` 标记新版本。
2. 确认目标提交已通过 [CI](../.github/workflows/ci.yml)，将对应的 `vX.Y.Z` 标签推到远端。[发布工作流](../.github/workflows/release.yml)会核对版本、运行核心测试、用项目签名证书构建双架构应用并验证 DMG。
3. 工作流上传 `TopSwitch-X.Y.Z.dmg` 和 `.sha256` 后，会把 Cask 的版本和校验值提交到 `main`。核对 [Cask](../Casks/topswitch.rb) 和实际发布文件，避免用本地重打包的校验值覆盖线上记录。

### 本地检查

从项目根目录运行。打包会替换 `build/release/` 下同版本的 DMG 和校验文件；正式构建另要求 Xcode 26 或更高版本的分层图标资源。

```bash
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
make release VERSION="$version"
./scripts/test_install.sh "$version"
```

验证脚本会在临时目录检查签名、架构、资源和最低系统版本；仅在 GitHub 托管的 CI 环境中，脚本还会实际启动安装后的应用。

如需手动修复 Cask，请从**已发布的 DMG** 计算 SHA-256，再用 [`scripts/update_cask.sh`](../scripts/update_cask.sh) 更新本地文件（参数依次为版本号和 64 位十六进制校验值）。
