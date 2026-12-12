# TopSwitch 的 Homebrew 安装与发版

[项目主页](../README.md) · [使用指南](GUIDE.md) · [安全与隐私](SECURITY.md) · [贡献指南](CONTRIBUTING.md)

## 安装

TopSwitch 支持 macOS 13 及以上版本的 Apple Silicon 和 Intel Mac。下面的命令从项目仓库安装 [topswitch Cask](../Casks/topswitch.rb)。先核对仓库地址，确认可信后[仅授权此 Cask](https://docs.brew.sh/Tap-Trust)。如果本机的 Homebrew 没有这条命令，跳过第二行。

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust --cask gotit-zhx/top-switch/topswitch
brew install --cask topswitch
```

首次打开后可先点「无需授权，先试试手势」。要启用菜单栏滚动切换，点「打开系统设置」并为 TopSwitch 开启辅助功能权限。之后也可从菜单栏卡片或设置窗口底部点「去授权」。

## 升级与卸载

可以从「设置 → 关于」查看已安装的版本。升级前请退出 TopSwitch。正式版沿用项目的签名身份。若 macOS 再次要求授权，请确认系统设置中的应用是已安装的版本。

```bash
brew update
brew upgrade --cask topswitch
```

普通卸载保留本地偏好。仅在确定要同时移除快捷键、应用例外和临时暂停记录等设置时，才选择带 [`--zap`](https://docs.brew.sh/Manpage) 的命令。

```bash
brew uninstall --cask topswitch

# 如需同时清除偏好，改用下面这条命令
# brew uninstall --cask --zap topswitch
```

## 安装包校验

发布包使用项目自签名证书，未经 Apple 公证。手动下载时，从[同一版本的发布页](https://github.com/Gotit-zhx/top-switch/releases)下载 DMG 和对应的 `.dmg.sha256`。在下载目录运行 `shasum -a 256 -c TopSwitch-X.Y.Z.dmg.sha256`，将 `X.Y.Z` 换成实际版本号。

校验值只能确认文件与发布记录是否一致。如果校验失败或系统提示应用已损坏，请停止安装，核对来源并重新下载。若系统提示无法验证开发者，请参阅 [Apple 关于安全打开应用的说明](https://support.apple.com/zh-cn/102445)。

## 维护者发版

1. 在 [Info.plist](../Resources/Info.plist) 中更新 `CFBundleShortVersionString` 并递增 `CFBundleVersion`，在[更新日志](CHANGELOG.md)中用 `## [X.Y.Z] - YYYY-MM-DD` 标记新版本。
2. 确认目标提交已通过 [CI](../.github/workflows/ci.yml)，将对应的 `vX.Y.Z` 标签推到远端。[发布工作流](../.github/workflows/release.yml)会核对版本、运行核心测试、用项目签名证书构建双架构应用并验证 DMG。
3. 工作流上传 `TopSwitch-X.Y.Z.dmg` 和 `.sha256` 后，会把 Cask 的版本和校验值提交到 `main`。核对 [Cask](../Casks/topswitch.rb) 和实际发布文件，避免用本地重打包的校验值覆盖线上记录。

### 本地检查

从项目根目录运行。打包会替换 `build/release/` 下同版本的 DMG 和校验文件。正式构建另要求 Xcode 26 或更高版本的分层图标资源。

```bash
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
make release VERSION="$version"
./scripts/test_install.sh "$version"
```

验证脚本会在临时目录检查签名、架构、资源和最低系统版本。仅在 GitHub 托管的 CI 环境中，脚本还会实际启动安装后的应用。

如需手动修复 Cask，请从**已发布的 DMG** 计算 SHA-256，再用 [`scripts/update_cask.sh`](../scripts/update_cask.sh) 更新本地文件。脚本参数依次为版本号和 64 位十六进制校验值。
