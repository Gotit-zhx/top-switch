# Homebrew 安装与发版说明

> 返回 [项目主页](../README.md) · [文档目录](README.md)

本仓库已内置 Homebrew Cask（[`Casks/topswitch.rb`](../Casks/topswitch.rb)），直接用 `brew` 就能安装、升级和卸载。

---

## 用户使用

### 安装

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust gotit-zhx/top-switch
brew install --cask topswitch
```

- **关于 `brew trust`**：新版 Homebrew（7+）第一次安装第三方仓库软件时需要手动信任一次；旧版本如果没有这个命令，直接跳过第二行。
- **首次打开提示**：安装完成后软件在 `/Applications/TopSwitch.app`。如果首次双击提示「已损坏」或「无法验证开发者」，在终端执行一次：
  ```bash
  xattr -cr /Applications/TopSwitch.app
  ```

### 升级

```bash
brew update
brew upgrade --cask topswitch
```

官方安装包均使用同一张固定签名证书，通过 Homebrew 升级后会保留之前授予的「辅助功能」权限，一般不需要重新授权。

### 卸载

```bash
# 只卸载软件，保留设置
brew uninstall --cask topswitch

# 卸载软件并清除本地设置
brew uninstall --cask --zap topswitch
```

---

## 维护者发版

### 方式 A：Tag 触发 GitHub Actions（推荐）

前置条件：更新 `Resources/Info.plist` 版本号与 `docs/CHANGELOG.md`，提交到 `main`。

```bash
git tag vX.Y.Z
git push origin vX.Y.Z
```

[`.github/workflows/release.yml`](../.github/workflows/release.yml) 会自动完成：

1. 在 `macos-26` 运行 `make test`。
2. 编译分层图标，用持久化证书签名打包 Universal Binary（`arm64` + `x86_64`）并生成 `TopSwitch-X.Y.Z.dmg` 及 `.sha256`。
3. 在隔离目录安装并验证签名、SDK、首次启动和重开。全部通过后创建 GitHub Release 并上传产物。
4. 回写 `Casks/topswitch.rb` 的 `version` / `sha256` 并推送到 `main`。

### 方式 B：本地打包与更新 Cask

```bash
make release VERSION=X.Y.Z
./scripts/update_cask.sh X.Y.Z "$(awk '{print $1}' build/release/TopSwitch-X.Y.Z.dmg.sha256)"
```

> 仓库需保持 Public 且对应 GitHub Release 包含 `TopSwitch-X.Y.Z.dmg`，外部用户才能通过 `brew install --cask topswitch` 下载。
