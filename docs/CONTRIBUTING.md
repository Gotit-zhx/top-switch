# 参与 TopSwitch 开发与贡献

[中文主页](README_ZH.md) · [English](../README.md) · [文档目录](README.md) · [使用指南](GUIDE.md) · [安全与隐私](SECURITY.md) · [Homebrew 与校验](HOMEBREW.md)

不管是修正文档错别字、提出更顺手的手势建议，还是提交 Swift 代码补丁，都欢迎参与。

---

## 非代码贡献

- **提问与建议**：可通过「设置 → 关于 → 反馈」或在 [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose) 用中文或英文留言。描述异常时请附上 TopSwitch 与 macOS 版本、输入设备、复现步骤和菜单栏状态，截图前注意遮盖个人隐私。
- **文档与翻译**：若发现引导表述不清或英文文案不够地道，欢迎直接提 Issue 或 PR。
- **安全漏洞**：请勿发公开 Issue，详见 [安全与隐私](SECURITY.md#反馈与安全漏洞报告)。

---

## 本地构建

TopSwitch 支持 macOS 13+（Apple Silicon 与 Intel），在 [Package.swift](../Package.swift) 中声明 Swift 5.9，**零第三方包依赖**。本机安装 Apple Command Line Tools 即可编译与测试；正式构建会用 Xcode 26 或更高版本的 `actool` 编译[分层图标](../Resources/AppIcon.icon/)，仅有命令行工具时自动回退到 ICNS 图标。

在仓库根目录运行以下命令即可完成核心测试与应用构建（无需安装或开启辅助功能权限）：

```bash
make test
make build
```

[`make build`](../scripts/build_app.sh) 会生成并校验 `build/TopSwitch.app`（本地未配置签名身份时默认使用临时签名；本地签名与正式发布版不同，首次运行可能需要重新授权）。

常用命令速查：
- `make lint-hot-path`：检查事件监听热路径、锁安全与零调试泄露边界（`make test` 会自动先执行）。
- `make lint`：使用 `.swift-format` 对 `Sources` 和 `Tests` 执行严格代码规范检查。
- `make bench-core`：在优化编译下运行核心热路径微基准测试。
- `TOPSWITCH_UNIVERSAL=1 make build`：检查双架构（arm64 + x86_64）通用构建。
- `make run`：构建并直接打开本地应用。
- `make install`：构建并**替换** `/Applications/TopSwitch.app`，随后移除构建目录里的副本。
- `make clean`：清空 `.build/` 和 `build/`（包含本地截图和发布包，需要留存的文件请先另存）。

---

## 按改动范围选择测试

`make test` 会通过 Swift Testing 运行全部核心与应用层测试；界面相关测试需要在已登录的 macOS 图形桌面会话中运行：

| 命令 | 覆盖内容 |
| --- | --- |
| `make test` | `lint-hot-path` + 全量 [`TopSwitchCoreTests`](../Tests/TopSwitchCoreTests/) 与 [`TopSwitchAppTests`](../Tests/TopSwitchAppTests/) |
| `make test-experience` | 运行 `TopSwitchAppSuite`，通过协议 DI 端口回放设置、无障碍、菜单、权限与应用例外 |
| `make test-endurance` | 以 Release 优化配置运行 `EnduranceTests`（120 Hz 多小时等效加速回放与实时节奏校验），日志输出在 `.build/experience/endurance.log` |

离屏回放无法覆盖真实桌面切换、系统授权弹窗和菜单栏背景合成，涉及这些部分时请在 PR 中注明需要实机复核。历史测试记录见 [工作流复测](qa/pro-workflows.md) 与 [界面复测](qa/native-appearance.md)。

---

## 代码结构与提交约定

详细工程与代码规范见根目录 [`AGENTS.md`](../AGENTS.md)：

- **[TopSwitchCore](../Sources/TopSwitchCore/)**：偏好模型、快捷键、菜单栏命中、手势识别、事件监听、桌面与应用切换。调整触发条件时，请同步在 [`TopSwitchCoreTests`](../Tests/TopSwitchCoreTests/) 补充鼠标与触控板场景。
- **[TopSwitchApp](../Sources/TopSwitchApp/)** 与 **[TopSwitch](../Sources/TopSwitch/main.swift)**：`TopSwitchApp` 管理应用生命周期、菜单栏原生菜单、权限引导、设置与热键，`TopSwitch` 为薄入口。应用例外菜单保留打开时的目标应用和操作；试滑区使用独立识别器，不触发真实切换。界面与体验用例补充在 [`TopSwitchAppTests`](../Tests/TopSwitchAppTests/)。
- **依赖注入与测试隔离**：系统边界通过协议端口注入，禁止新增 `sed` 源码改写或探针拼接脚本；测试必须使用隔离的 `UserDefaults(suiteName:)`。
- **中英文文案同步**：界面文案集中在 [语言资源](../Sources/TopSwitchCore/Resources/)，修改时请同步维护 `en.lproj` 和 `zh-Hans.lproj` 的键名与占位符，并检查浅深色模式、键盘导航和辅助功能标签。
- **兼容性与生命周期**：使用新 API 时通过 `@available` 检查版本并兼容 macOS 13；统一使用 `OSAllocatedUnfairLock`，避免在 `TopSwitchCore` 中同步阻塞或等待主线程；视图状态可参考 [`ViewState`](../Sources/TopSwitchApp/DesignComponents.swift) 以兼容独立命令行工具；关闭窗口后释放授权指引和设置窗口。
- **提交 PR 前**：运行 `make lint-hot-path`、`make lint`、`make test` 和 `make build`，按需补充测试；如果改动影响了用户可见行为，请同步更新中英文 README、[使用指南](GUIDE.md)、[常见问题](FAQ.md)和[更新日志](CHANGELOG.md)，并按 [PR 模板](../.github/PULL_REQUEST_TEMPLATE.md) 说明验证情况。

---

## 维护者发版

> 以下内容面向仓库维护者，记录正式发版与本地打包验证流程。

1. 在 [Info.plist](../Resources/Info.plist) 中更新 `CFBundleShortVersionString` 并递增 `CFBundleVersion`，在 [更新日志](CHANGELOG.md) 中用 `## [X.Y.Z] - YYYY-MM-DD` 标记新版本。
2. 确认目标提交已通过 [CI](../.github/workflows/ci.yml)，将对应的 `vX.Y.Z` 标签推到远端。[发布工作流](../.github/workflows/release.yml) 会核对版本、运行核心测试、用项目签名证书构建双架构应用并验证 DMG。
3. 工作流上传 `TopSwitch-X.Y.Z.dmg` 和 `.sha256` 后，会把 Cask 的版本和校验值提交到 `main`。核对 [Cask](../Casks/topswitch.rb) 和实际发布文件，避免用本地重打包的校验值覆盖线上记录。
4. 拉取最新 `main` 后，按 [GEO & SEO 现状与维护索引](GEO_SEO.md) 同步更新 [`CITATION.cff`](../CITATION.cff) 并运行 `python3 scripts/build_site.py --out _site --sync-root --check` 刷新 `llms.txt` 与官网。

### 本地检查

从项目根目录运行。打包会替换 `build/release/` 下同版本的 DMG 和校验文件；正式构建另要求 Xcode 26 或更高版本的分层图标资源：

```bash
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
make release VERSION="$version"
./scripts/test_install.sh "$version"
```

验证脚本会在临时目录检查签名、架构、资源和最低系统版本；仅在 GitHub 托管的 CI 环境中，脚本还会实际启动安装后的应用。

如需手动修复 Cask，请从**已发布的 DMG** 计算 SHA-256，再用 [`scripts/update_cask.sh`](../scripts/update_cask.sh) 更新本地文件（参数依次为版本号和 64 位十六进制校验值）。
