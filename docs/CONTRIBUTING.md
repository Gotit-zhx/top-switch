# 贡献指南与架构说明

> 返回 [项目主页](../README.md) · [文档目录](README.md)

## 环境要求

- macOS 13.0+（Apple Silicon / Intel）
- Apple Command Line Tools（Swift 5.9+，无需完整 Xcode）

## 常用命令

```bash
make test                    # 运行 28 项核心单元测试（TopSwitchTests）
make build                   # 编译 Release 并输出 build/TopSwitch.app（已禁用 Spotlight 索引并注销 LS 记录）
make run                     # 编译并启动
make install                 # 安装到 /Applications/TopSwitch.app 并清理 build/TopSwitch.app
make release VERSION=X.Y.Z   # 打包 Universal Binary DMG 与 SHA-256（产物在 build/release/）
make clean                   # 清理 build/ 并注销残留 LaunchServices 注册项
```

## 目录结构

```text
top-switch/
├── Package.swift                        # SwiftPM 配置（零第三方依赖）
├── Makefile
├── Casks/topswitch.rb                   # Homebrew Cask 定义
├── Resources/Info.plist                 # LSUIElement 应用配置
├── scripts/
│   ├── generate_icon.swift              # 生成多分辨率 AppIcon.icns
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
    ├── TopSwitch/                       # AppKit 生命周期 + 懒加载侧边栏 SwiftUI 窗口（关闭即释放）+ 快捷键录制 + 单实例守卫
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
