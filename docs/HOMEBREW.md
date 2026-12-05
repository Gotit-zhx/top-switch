# Homebrew 安装与发版指南

> 返回 [项目主页](../README.md) · [文档中心](README.md)

TopSwitch 仓库内置了标准 Homebrew Cask 定义（[`Casks/topswitch.rb`](../Casks/topswitch.rb)），**无需额外维护独立 Tap 仓库**，用户可直接通过 Homebrew 安装、更新与彻底卸载。

---

## 用户安装

### 1. 添加仓库 Tap、信任并安装

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust gotit-zhx/top-switch
brew install --cask topswitch
```

> **关于 `brew trust`**：Homebrew 7+ 出于供应链安全策略，默认会拒绝加载所有非官方 Tap 的 Cask 并提示 `Refusing to load cask ... from untrusted tap`。执行一次 `brew trust gotit-zhx/top-switch` 即可信任并正常安装与升级（若使用旧版 Homebrew 无此子命令可直接跳过该行）。
>
> **首次打开提示**：安装完成后，TopSwitch 会自动放入 `/Applications/TopSwitch.app`。由于开源版使用持久化自签名证书（未接入付费 Apple Developer ID 公证），若首次双击时 macOS 提示「已损坏或无法验证开发者」，执行一次 `xattr -cr /Applications/TopSwitch.app` 即可打开，随后按引导授予「辅助功能」权限即可使用。

### 2. 升级到最新版本（免重复授权）

```bash
brew upgrade --cask topswitch
```

> **更新免重复授权说明**：官方 Release 与 Homebrew 均使用同一张持久化代码签名证书签发，并将签名约束（Designated Requirement）固定绑定到 `com.topswitch.app` + 证书指纹，而非单次构建的二进制哈希（`cdhash`）。因此升级版本后 macOS 会直接继承已授予的「辅助功能」权限，无需重新勾选或拖拽授权。

### 3. 卸载与彻底清理配置

```bash
# 仅卸载应用（保留个人偏好设置）
brew uninstall --cask topswitch

# 卸载并同时清除本地偏好设置文件
brew uninstall --cask --zap topswitch
```

---

## 维护者发版流程

项目已内置通用二进制（Apple Silicon `arm64` + Intel `x86_64`）打包脚本与 GitHub Actions 自动发版工作流。

### 方式 A：打 Tag 自动发版（推荐）

推送 `vX.Y.Z` 格式的版本标签后，[`.github/workflows/release.yml`](../.github/workflows/release.yml) 会自动执行：

1. 在 `macos-15` Runner 上运行全部单元测试 (`make test`)；
2. 构建 Universal Binary (`arm64` + `x86_64`) 的 `TopSwitch.app` 并生成带 `Applications` 快捷方式的 `TopSwitch-X.Y.Z.dmg`；
3. 计算 SHA-256 校验值，创建 GitHub Release 并上传 `.dmg` 与 `.sha256` 资产；
4. 自动更新 `Casks/topswitch.rb` 中的 `version` 与 `sha256`（若仓库允许 Actions 写入 `main` 分支，则自动提交更新；否则可在 Release 日志中复制生成的 SHA-256 手动更新）。

```bash
# 1. 确保 Resources/Info.plist 与 docs/CHANGELOG.md 已更新到目标版本号
# 2. 打标签并推送，触发自动发版
git tag v1.0.0
git push origin v1.0.0
```

### 方式 B：本地打包并更新 Cask

也可以在本地一键生成发布压缩包与 SHA-256，并同步更新 `Casks/topswitch.rb`：

```bash
# 生成 build/release/TopSwitch-1.0.0.dmg 及 .sha256
make release VERSION=1.0.0

# 将最新版本号与 SHA-256 写入 Casks/topswitch.rb
./scripts/update_cask.sh 1.0.0 "$(awk '{print $1}' build/release/TopSwitch-1.0.0.dmg.sha256)"
```

> **注意**：为了让其他用户通过 `brew tap` 与 `brew install --cask topswitch` 公开下载，请确保 GitHub 仓库已设为 **Public**，并已发布对应的 GitHub Release（例如 `v1.0.0`，包含资产 `TopSwitch-1.0.0.dmg`）。
