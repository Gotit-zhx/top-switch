# TopSwitch

**TopSwitch** 是一款轻量级原生 macOS 菜单栏工具（Swift 编写，零第三方依赖）：将鼠标移动到任意显示器顶部菜单栏（状态栏）区域，通过**滚动鼠标滚轮**或**触控板双指滑动 / 妙控鼠标滑动**，即可快速切换左右桌面（Spaces）。

## 功能特性

- **全宽顶部菜单栏触发**：支持单屏、多显示器任意排列、MacBook 刘海屏及全屏应用空间顶部菜单栏。
- **同时支持滚轮与触控板手势**：
  - 默认映射：滚轮向上 / 双指向左滑（或向上滑）→ 切换到**左侧桌面**；滚轮向下 / 双指向右滑（或向下滑）→ 切换到**右侧桌面**。
  - 自动适配 macOS「自然滚动」设置，并在菜单栏设置面板中支持**分别独立反转**鼠标滚轮方向与手势滑动方向。
- **防误触与流畅体验**：
  - 单次手势仅切换一个桌面，自动过滤触控板惯性（Momentum）事件。
  - 在普通应用窗口内起手滚动并滑入菜单栏时不会误触发切屏。
  - 可调节手势触发灵敏度（`8–60 pt`）与鼠标滚轮冷却间隔（`100–600 ms`）。
  - 支持按住 `⌥ Option` 键临时跳过拦截，方便使用第三方状态栏音量/亮度滚轮插件。
- **尊重系统快捷键**：自动读取 macOS 调度中心「向左/右移动一个空间」快捷键配置（即便系统设置中暂时关闭了该快捷键也可正常切换）。
- **无 Dock 图标常驻与独立设置窗口**：支持开机自动启动、左键设置弹窗、右键快捷菜单，并提供独立的 **「TopSwitch 设置」** 窗口；支持一键 **隐藏状态栏中的图标**（隐藏后仍后台正常运行，随时可通过双击应用 / Spotlight 搜索 TopSwitch 或快捷键 `⌃⌥⌘,` 重新呼出设置窗口）。

## 构建与运行

无需安装完整 Xcode，系统自带 Command Line Tools（Swift 5.9+）即可构建：

```bash
# 运行单元测试
make test

# 编译 Release 版本并打包 build/TopSwitch.app
make build

# 编译并直接启动 TopSwitch.app
make run

# 安装到 /Applications/TopSwitch.app（推荐，便于开启“开机自动启动”）
make install
```

## 首次使用：授予“辅助功能”权限

由于 TopSwitch 需要监听顶部菜单栏滚轮事件并触发桌面切换，首次启动时需要授予辅助功能权限：

1. 启动 `TopSwitch.app` 后，点击顶部菜单栏右侧的 TopSwitch 图标打开设置面板。
2. 点击橙色提示卡中的 **「打开辅助功能设置」**（或手动前往 **系统设置 → 隐私与安全性 → 辅助功能**）。
3. 勾选 **TopSwitch**（若列表中没有，点击「在 Finder 中显示」并将 `TopSwitch.app` 拖入列表）。
4. 授权后无需重启应用，约 1.5 秒内自动激活并显示绿色 **「运行中」** 状态。

> **开发重新编译提示**：若修改代码后重新执行 `make build` 生成了新的 Ad-Hoc 签名应用，macOS 可能需要刷新一次旧权限记录，可执行：
> ```bash
> tccutil reset Accessibility com.topswitch.app
> ```
> 然后在系统设置中重新勾选 TopSwitch 即可。

## 项目结构

- `Sources/TopSwitchCore/`：核心库（配置模型、多屏菜单栏坐标几何、滚轮与手势状态机、SkyLight 桌面切换引擎、`CGEventTap` 事件监听服务）
- `Sources/TopSwitch/`：菜单栏状态项、SwiftUI 设置弹窗与开机自启管理
- `Sources/TopSwitchTests/`：核心逻辑单元测试套件
- `scripts/build_app.sh` & `scripts/generate_icon.swift`：自动生成 `.icns` 图标、打包 `.app` 并完成代码签名
