# 贡献指南与项目架构 (Contributing)

> 返回 [项目主页](../README.md) · [文档中心](README.md)

感谢你对 **TopSwitch** 的关注！欢迎提交 Bug 报告、功能建议或 Pull Request。

## 开发环境要求

- **macOS 13.0 (Ventura)** 或更高版本（支持 Apple Silicon 与 Intel）
- Apple Command Line Tools（Swift 5.9+，**无需安装完整 Xcode**）

## 本地构建与测试

```bash
# 克隆仓库
git clone https://github.com/Gotit-zhx/top-switch.git
cd top-switch

# 运行全部单元测试
make test

# 编译 Release 版本并打包 build/TopSwitch.app
make build

# 编译并立即运行
make run

# 安装到 /Applications/TopSwitch.app
make install

# 构建通用二进制（arm64 + x86_64）DMG 安装包 build/release/TopSwitch-<version>.dmg
make release VERSION=1.0.0
```

## 项目架构

```text
top-switch/
├── Package.swift                                  # SwiftPM 包配置（零第三方依赖）
├── Makefile                                       # build / test / run / install / release / clean
├── Casks/
│   └── topswitch.rb                               # Homebrew Cask 分发定义
├── Resources/
│   └── Info.plist                                 # App Bundle 元数据（LSUIElement 无 Dock 图标）
├── scripts/
│   ├── generate_icon.swift                        # 基于 ImageIO 生成符合 macOS HIG 的 AppIcon.icns
│   ├── build_app.sh                               # Release 编译、打包与 Ad-Hoc 代码签名脚本
│   ├── package_release.sh                         # Universal Binary 打包与 SHA-256 生成脚本
│   └── update_cask.sh                             # 自动回写 Casks/topswitch.rb 版本号与校验值
├── docs/                                          # 统一文档中心与图文素材
│   ├── README.md                                  # 文档索引导航
│   ├── README_EN.md                               # English README
│   ├── GUIDE.md                                   # 详细使用指南与 FAQ
│   ├── HOMEBREW.md                                # Homebrew 安装与发版指南
│   ├── CHANGELOG.md                               # 更新日志
│   ├── CONTRIBUTING.md                            # 贡献指南（本文件）
│   ├── SECURITY.md                                # 安全与隐私说明
│   └── assets/                                    # 高清截图、图标与原理示意图
└── Sources/
    ├── TopSwitchCore/                             # 可独立测试的核心逻辑库
    │   ├── Models.swift                           # 配置模型、持久化与线程安全快照
    │   ├── MenuBarGeometry.swift                  # 多显示器 / 刘海屏 / 全屏空间菜单栏坐标命中
    │   ├── ScrollGestureRecognizer.swift          # 滚轮、触控板与第三方平滑滚轮状态机
    │   ├── SpaceSwitcher.swift                    # SkyLight 符号热键与空间边界守卫
    │   ├── NativeAppSwitcher.swift                # macOS 原生 ⌘+Tab 会话合成器
    │   └── EventTapService.swift                  # CGEventTap 事件监听与物理 Option 键兜底
    ├── TopSwitch/                                 # AppKit + SwiftUI 原生菜单栏与设置窗口
    └── TopSwitchTests/                            # 零依赖核心单元测试套件
```

## 代码约定

- **`Sources/TopSwitchCore/`**：尽量保持纯函数、值类型与零 UI 依赖，确保可被单元测试直接覆盖。
- **`Sources/TopSwitch/`**：AppKit 生命周期与 SwiftUI 原生界面。
  - **重要**：为保证仅安装 Command Line Tools（无完整 Xcode / `SwiftUIMacros` 插件）的环境也能零障碍编译，请通过 `@ObservedObject` 管理 SwiftUI 视图状态，**不要引入 `@State` 宏**。
  - 兼容 macOS 13.0+，避免未经 `@available` 守卫使用 macOS 14+ 专属 API。
- **`Sources/TopSwitchTests/`**：无外部框架依赖的轻量测试运行器，任何涉及手势识别、坐标计算或配置模型的改动均应补充对应单元测试。

## 提交 Pull Request 前请检查

1. `make test` 全部用例通过且无报错。
2. `make build` 成功生成并通过 `codesign --verify --deep --strict` 校验。
3. 保持界面简洁克制，遵循 Apple macOS Human Interface Guidelines（HIG）。
4. 若修改了面向用户的功能或配置项，请同步更新 `README.md`、`docs/GUIDE.md` 与 `docs/CHANGELOG.md`。
