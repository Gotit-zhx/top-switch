<div align="center">

<img src="docs/assets/app-icon.png" alt="TopSwitch Icon" width="112" height="112" />

# TopSwitch

**在 macOS 顶部菜单栏滚一下滚轮，直接切桌面和切应用**

[![macOS](https://img.shields.io/badge/macOS-13.0%2B-007AFF?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Arch](https://img.shields.io/badge/Apple%20Silicon%20%26%20Intel-Universal-111827)](#安装)
[![Homebrew](https://img.shields.io/badge/Homebrew-Cask-FBB040?logo=homebrew&logoColor=white)](docs/HOMEBREW.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-34C759.svg)](LICENSE)

简体中文 | [English](docs/README_EN.md)

[安装](#安装) · [界面预览](#界面预览) · [快速上手](#快速上手) · [使用指南](docs/GUIDE.md) · [文档目录](docs/README.md)

</div>

---

开着好几个桌面办公时，用鼠标来回找快捷键或抬手去划触控板挺麻烦的。

**TopSwitch** 可以让你直接把鼠标移到屏幕最上方的菜单栏，滚一下鼠标滚轮，或者在触控板上双指划一下，就能切换左右桌面。如果同时按住 **`⌥ Option`** 滚动，就会调出 macOS 自带的 **`⌘ + Tab`** 应用切换栏。

它是一个纯本地运行的轻量小工具，没有多余的界面和后台负担，也不联网。

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/assets/demo-space-switch.svg" alt="顶部菜单栏滚动切换桌面演示" width="420" />
      <br />
      <sub><strong>切换桌面</strong>：鼠标移到顶部菜单栏，滚轮或双指滑动直接切屏</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/assets/demo-app-switch.svg" alt="按住 Option 滚动切换应用演示" width="420" />
      <br />
      <sub><strong>切换应用</strong>：在菜单栏按住 <code>⌥ Option</code> 滚动，呼出系统原生 <code>⌘ + Tab</code></sub>
    </td>
  </tr>
</table>

---

## 主要功能

- **整条菜单栏都能触发**：不用费劲瞄准某个小图标，鼠标贴到屏幕最上面任意位置都能切屏。多显示器（横排、竖排都行）、MacBook 刘海屏以及全屏应用里都可以直接用。
- **按住 `⌥ Option` 切换应用**：直接呼出系统自带的 `⌘ + Tab` 切换栏，松开 `⌥` 就切过去，按 `Esc` 取消，也支持原生自带的 `Q` 退出、`H` 隐藏和鼠标点击。光标离开菜单栏时，其他软件里的 `⌥ + 滚轮` 缩放完全不受影响。
- **四个方向单独设置**：鼠标的上下、左右滚动，和触控板的上下、左右滑动，各有独立的反转开关，按自己的习惯调就行；切桌面和切应用共用这套方向设置。
- **减少误触，兼容常见鼠标工具**：
  - 切到最左或最右桌面后继续滚，不会误跳回去；
  - 过滤触控板松手后的惯性滑动和滚轮回弹，一次轻扫只切一屏；
  - 刷网页时不小心把鼠标甩到顶部菜单栏，不会突然切走桌面；
  - 搭配 LinearMouse、Mos 等平滑滚动软件一起用也没问题。
- **安静省电，可隐藏图标**：平时待在后台几乎不占 CPU 和内存，也支持隐藏顶部状态栏图标，需要调设置时随时按 **`⌃⌥⌘ ,`** 呼出。
- **完全离线**：不联网、不收集数据、不记录键盘输入，代码全部开源（见 [安全与隐私说明](docs/SECURITY.md)）。

---

## 界面预览

<table>
  <tr>
    <td align="center" width="56%" rowspan="2">
      <img src="docs/assets/settings-window.png" alt="TopSwitch 设置窗口" width="420" />
      <br />
      <sub><strong>设置窗口</strong><br />鼠标与触控板的上下、左右方向都能单独反转，上方实时预览对应方向</sub>
    </td>
    <td align="center" width="44%">
      <img src="docs/assets/popover-card.png" alt="TopSwitch 菜单栏弹窗" width="248" />
      <br />
      <sub><strong>菜单栏快捷开关</strong><br />点一下就能暂停或开启，也能直接进设置</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="44%">
      <img src="docs/assets/onboarding-sheet.png" alt="TopSwitch 权限引导窗口" width="300" />
      <br />
      <sub><strong>辅助功能权限引导</strong><br />点开系统设置，把图标拖进去或打开开关即可生效</sub>
    </td>
  </tr>
</table>

---

## 安装

### 方式一：Homebrew（推荐）

支持 Apple Silicon 和 Intel Mac，以后用 Homebrew 升级时会自动保留已授予的权限：

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust gotit-zhx/top-switch
brew install --cask topswitch
```

> 说明：新版 Homebrew（7+）第一次安装第三方仓库软件时需要执行 `brew trust` 确认一下；如果提示没有这个命令，跳过这行直接装就行。后续升级用 `brew upgrade --cask topswitch`，彻底卸载用 `brew uninstall --cask --zap topswitch`。更多说明见 [Homebrew 指南](docs/HOMEBREW.md)。

### 方式二：下载 DMG 安装包

1. 前往 [Releases 页面](https://github.com/Gotit-zhx/top-switch/releases) 下载最新的 `TopSwitch-x.y.z.dmg`。
2. 双击打开，把 `TopSwitch.app` 拖进 **Applications（应用程序）** 文件夹。
3. 因为这是个人开源软件，没有购买苹果的付费开发者公证，首次打开如果系统提示「已损坏」或「无法验证开发者」，打开终端执行一次下面的命令就可以正常启动：
   ```bash
   xattr -cr /Applications/TopSwitch.app
   ```

<details>
<summary><strong>方式三：从源码编译（只需系统 Command Line Tools，不用装完整 Xcode）</strong></summary>

```bash
git clone https://github.com/Gotit-zhx/top-switch.git
cd top-switch
make install
```

</details>

---

## 快速上手

1. 在「应用程序」或聚焦搜索里打开 **TopSwitch**。
2. 首次打开会弹出权限引导窗：点击 **「打开系统设置」**，在「辅助功能」列表里打开 **TopSwitch** 的开关（也可以直接把引导窗左侧的图标拖进列表），授权后马上就能用，不用重启。
3. 把鼠标移到屏幕最上面的菜单栏，滚一下滚轮试试。

### 常用操作

| 想做什么 | 怎么操作 |
| --- | --- |
| 切换左 / 右桌面 | 光标移到顶部菜单栏，滚鼠标滚轮或触控板双指滑动 |
| 切换正在运行的应用 | 光标移到顶部菜单栏，按住 **`⌥ Option`** 滚动，松开 `⌥` 确认 |
| 取消切换 / 退出或隐藏选中应用 | 在应用切换栏显示期间按 **`Esc`** / **`Q`** / **`H`** |
| 打开设置（隐藏图标后也有效） | 按快捷键 **`⌃⌥⌘ ,`**，或再次打开 **TopSwitch** |

---

## 更多文档

- [详细使用指南与常见问题](docs/GUIDE.md)
- [Homebrew 安装、升级与发版说明](docs/HOMEBREW.md)
- [更新日志](docs/CHANGELOG.md)
- [安全与隐私说明](docs/SECURITY.md)
- [开发者贡献指南](docs/CONTRIBUTING.md)
- [文档目录](docs/README.md)

---

## 开源协议

本项目采用 [MIT License](LICENSE) 开源。
