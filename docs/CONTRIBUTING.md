# 参与 TopSwitch 开发与贡献

[返回项目主页](../README.md) · [使用指南](GUIDE.md) · [安全与隐私](SECURITY.md) · [安装与发版](HOMEBREW.md)

不管是随手修一处文档错别字、提一个更顺手的手势建议，还是提交 Swift 代码补丁，都很欢迎你一起把 TopSwitch 打磨得更好。

---

## 非代码贡献同样欢迎

- 可从「设置 → 关于 → 反馈」提问或建议，也可以在 [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues/new/choose) 用中文或英文留言。描述问题时顺手附上 TopSwitch 与 macOS 版本、输入设备、复现步骤和菜单栏状态，截图前记得遮掉个人隐私信息。
- **文档与翻译改进**：如果你发现引导里有看不懂的说法，或英文文案不够地道，直接提 Issue 或 PR 即可。
- **安全漏洞**：请勿发公开 Issue，详见 [安全与隐私说明](SECURITY.md#反馈与安全漏洞报告)。

---

## 本地构建

TopSwitch 支持 macOS 13+（Apple Silicon 与 Intel），在 [Package.swift](../Package.swift) 中声明 Swift 5.9，**零第三方包依赖**。本机只要装了 Apple Command Line Tools 就能直接编译测试；正式构建会用 Xcode 26 或更高版本的 `actool` 编译[分层图标](../Resources/AppIcon.icon/)，只有命令行工具时自动回退到 ICNS 图标。

在仓库根目录运行下面两条命令即可跑完核心测试并构建应用（无需安装或开启辅助功能权限）：

```bash
make test
make build
```

[`make build`](../scripts/build_app.sh) 会生成并校验 `build/TopSwitch.app`（本地未配签名身份时默认用临时签名；本地签名与正式发布版不同，首次试跑可能需要重新授权）。

常用命令速查：
- `make lint-hot-path`：检查事件监听热路径边界（`make test` 会自动先执行此项）。
- `make bench-core`：在优化编译下运行核心热路径微基准测试。
- `TOPSWITCH_UNIVERSAL=1 make build`：检查双架构（arm64 + x86_64）通用构建。
- `make run`：构建并直接打开本地应用。
- `make install`：构建并**替换** `/Applications/TopSwitch.app`，随后移除构建目录里的副本。
- `make clean`：清空 `.build/` 和 `build/`（包含本地截图和发布包，有需要留存的文件请先另存）。

---

## 按改动范围选择测试

界面相关测试需要在已登录的 macOS 图形桌面会话中运行：

| 命令 | 覆盖内容 |
| --- | --- |
| `make test-experience` | 在临时 SwiftPM 包中回放手势、设置、菜单、权限与应用例外，截图输出在 `.build/experience/screenshots/` |
| `make test-endurance` | 对内存中的识别器执行加速与定时回放，日志输出在 `.build/experience/endurance.log` |
| `TOPSWITCH_QA_UNIVERSAL=1 make test-experience` | 在装有 Rosetta 的 Apple Silicon Mac 上依次执行 arm64 与 x86_64 版本回放 |

双架构回放后可运行 `swift Tests/Experience/CompareAppearance.swift` 对比 `.build/experience/screenshots-arm64/` 与 `screenshots-x86_64/` 的同名截图，遇到 `DIFF` 或 `REVIEW` 请检查对应画面。离屏回放无法覆盖真实桌面切换、系统授权弹窗和菜单栏背景合成，涉及这些部分时请在 PR 中注明需要实机复核。历史测试记录见 [工作流复测](qa/pro-workflows.md) 与 [界面复测](qa/native-appearance.md)。

---

## 代码结构与提交约定

- **[TopSwitchCore](../Sources/TopSwitchCore/)**：偏好模型、快捷键、菜单栏命中、手势识别、事件监听、桌面与应用切换。调整触发条件时，请同步在 [TopSwitchTests](../Sources/TopSwitchTests/) 补充鼠标与触控板场景。
- **[TopSwitch](../Sources/TopSwitch/)** 管理应用生命周期、菜单栏的原生菜单、权限引导、设置和热键。应用例外菜单保留打开时的目标应用和操作。试滑区使用独立识别器，不触发真实切换。
- **体验测试探针同步**：[体验测试脚本](../scripts/test_experience.sh)会把探针追加到临时包源文件中调用私有方法；改动菜单、监听或录制器接口后请确认探针仍可正常编译通过。
- **中英文文案同步**：界面文案集中在 [语言资源](../Sources/TopSwitchCore/Resources/)，修改时请同步维护 `en.lproj` 和 `zh-Hans.lproj` 的键名与占位符，并检查浅深色模式、键盘导航和辅助功能标签。
- 使用新 API 时通过 `@available` 检查版本并兼容 macOS 13。视图状态可参考 [`ViewState`](../Sources/TopSwitch/DesignComponents.swift)，兼容独立命令行工具。避免在事件回调中同步等待主线程，关闭后要释放授权指引和设置窗口。
- **提交 PR 前**：至少运行 `make test` 和 `make build`，按需补充测试；如果改动影响了用户可见行为，请顺手更新中英文 README、[使用指南](GUIDE.md)和[更新日志](CHANGELOG.md)，并按 [PR 模板](../.github/PULL_REQUEST_TEMPLATE.md) 说明验证情况。
