# 贡献指南与架构说明

> 返回 [项目主页](../README.md) · [文档目录](README.md)

## 环境要求

- macOS 13.0+（Apple Silicon / Intel）
- Apple Command Line Tools（Swift 5.9+）可构建 ICNS 版。正式发布采用 Xcode 26 或更高版本，通过 actool 编译分层图标。

## 常用命令

```bash
make test                    # 运行核心单元测试（TopSwitchTests）
make test-experience         # 独立体验检查，发现与预期不符的场景时返回非零
TOPSWITCH_QA_UNIVERSAL=1 make test-experience  # Apple Silicon 已安装 Rosetta 时，分别执行两种架构的 Release 回放
swiftc -O Tests/Experience/CompareAppearance.swift -o .build/compare-appearance
.build/compare-appearance    # 双架构回放完成后对比同名截图
make test-endurance          # 345.6 万帧加速回放和约 8 秒的 120 Hz 定时回放
make build                   # 编译 Release 并输出 build/TopSwitch.app（已禁用 Spotlight 索引并注销 LS 记录）
make run                     # 编译并启动
make install                 # 安装到 /Applications/TopSwitch.app 并清理 build/TopSwitch.app
make release VERSION=X.Y.Z   # 打包 Universal Binary DMG 与 SHA-256（产物在 build/release/）
make clean                   # 清理 build/ 并注销残留 LaunchServices 注册项
```

体验检查在有图形会话的 macOS 上运行，详见[场景方案](qa/plan.md)、[工作流实测](qa/pro-workflows.md)和[原生界面与外观复测](qa/native-appearance.md)。它使用临时包和独立偏好，渲染文件位于 `.build/experience/screenshots/`。双架构模式会分别输出到同目录下的 `screenshots-arm64/` 和 `screenshots-x86_64/`。CI 在 macOS 26 下构建、挂载并启动安装包，然后执行隔离回放。任何 DIFF 都应复查，界面截图与真机清单另外验收。

## 目录结构

```text
top-switch/
├── Package.swift                        # SwiftPM 配置（零第三方依赖）
├── Makefile
├── Casks/topswitch.rb                   # Homebrew Cask 定义
├── Resources/Info.plist                 # LSUIElement 应用配置
├── Tests/Experience/                    # 隔离的工作流检查、界面回放和耐久测试
├── scripts/
│   ├── test_experience.sh               # 在临时包内加载真实视图与回调
│   ├── test_endurance.sh                # 独立识别器输入量与定时回放
│   ├── generate_icon.swift              # 生成 1x / 2x 应用图标，--variants 同时输出深色和单色资源
│   ├── macos_sdk.sh                    # 将所选 SDK 传入链接器并核对每个架构的构建版本
│   ├── test_install.sh                 # 校验 DMG、复制安装、签名及资源，托管 CI 另测首次启动
│   ├── build_app.sh                     # Release 编译、strip -x、签名、写入 .metadata_never_index
│   ├── package_release.sh               # Universal Binary DMG 打包与 SHA-256 计算
│   └── update_cask.sh                   # 更新 Casks/topswitch.rb 版本与校验值
└── Sources/
    ├── TopSwitchCore/                   # 无 UI 依赖的核心库
    │   ├── Models.swift                 # 配置、UserDefaults 迁移与线程安全快照
    │   ├── Localization.swift           # 标准 .lproj 自动发现与回退加载器（L10n）
    │   ├── Resources/                   # 多语言词表（en.lproj / zh-Hans.lproj，新增语种只需加 .lproj）
    │   ├── Shortcuts.swift              # 修饰键/组合键模型与系统/应用内冲突检测器
    │   ├── MenuBarGeometry.swift        # 多屏 / 刘海屏 / 全屏菜单栏命中计算
    │   ├── ScrollGestureRecognizer.swift# 滚轮、触控板与第三方平滑滚动状态机
    │   ├── SpaceSwitcher.swift          # SkyLight 符号热键读取与空间边界守卫
    │   ├── NativeAppSwitcher.swift      # 原生 ⌘+Tab 会话合成
    │   └── EventTapService.swift        # 独立高优先级线程 CGEventTap（常驻仅监听滚轮 + 按需交互 Tap + 头插自检）
    ├── TopSwitch/                       # AppKit 生命周期 + NSToolbar 设置窗口与 SwiftUI 表单（关闭即释放）+ 快捷键录制 + 单实例守卫
    └── TopSwitchTests/                  # 零框架依赖单元测试
```

## 开发约束

- **无完整 Xcode 兼容**：`Sources/TopSwitch/` 禁止使用 `@State` 宏（依赖 Xcode `SwiftUIMacros` 插件），统一使用 `@ObservedObject` 管理视图状态。
- **最低系统版本**：兼容 macOS 13.0+；使用 macOS 14+ API 必须加 `@available`。
- **低开销与线程安全**：
  - `EventTapService` 回调运行在独立 `.userInteractive` 线程（`com.topswitch.event-tap`），严禁在回调内访问 AppKit / `NSEvent` 或同步切回主线程；
  - 常驻 Tap 仅监听 `scrollWheel`，非菜单栏滚轮走快速放行路径；
  - SwiftUI 窗口/Popover 保持按需创建、关闭释放，避免后台常驻视图开销。
- **核心解耦**：`Sources/TopSwitchCore/` 保持零 UI 依赖，改动识别器、几何命中或配置模型时同步补充 `Sources/TopSwitchTests/` 用例。
- **多语言扩展**：所有界面文案统一存放在 `Sources/TopSwitchCore/Resources/<lang>.lproj/Localizable.strings`（以 `en.lproj` 为基准回退语言）。新增语言只需复制 `en.lproj/Localizable.strings` 为目标 `<lang>.lproj/Localizable.strings` 并翻译，无需修改 Swift 代码；运行 `make test` 会自动校验各语种 Key 与占位符一致性。

## 提交 PR 前检查

1. `make test` 全部通过。
2. `swift build -c release` 无报错（若执行了 `make build`，验证签名后运行 `make clean` 避免本机残留 `build/TopSwitch.app`）。
3. 改动用户可见功能或配置项时，同步更新 `README.md`、`docs/GUIDE.md`、`docs/CHANGELOG.md`。
