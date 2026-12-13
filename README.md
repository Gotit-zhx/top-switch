<p align="center">
  <img src="docs/assets/app-icon.png" width="88" height="88" alt="TopSwitch 应用图标">
</p>

<h1 align="center">TopSwitch</h1>

<p align="center">
  用鼠标或触控板切换桌面和应用。
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>下载</strong></a> ·
  <a href="#安装与授权">安装与授权</a> ·
  <a href="docs/GUIDE.md">使用指南</a> ·
  <a href="docs/README_EN.md">English</a>
</p>

## 在菜单栏滚动

- **切换桌面**　在菜单栏任意位置拨动滚轮，或用双指左右滑动。
- **切换应用**　按住 `⌥ Option` 滚动选择应用，松开确认，按 `Esc` 取消。
- **防止误切**　在网页里开始滚动，即使指针移进菜单栏，滚动的仍是网页。

<p align="center">
  <img src="docs/assets/demo-space-switch-zh.svg" width="264" alt="切换桌面">
  <img src="docs/assets/demo-app-switch-zh.svg" width="264" alt="切换应用">
  <img src="docs/assets/demo-smart-zone-zh.svg" width="264" alt="从窗口内开始滚动">
</p>

## 分别设置鼠标和触控板

在「切换应用」的[方向设置](docs/GUIDE.md#分别调整桌面与应用方向)里，反转鼠标滚轮的上下方向，就能向上滚动选中下一个应用。触控板方向保持不变。

<p align="center">
  <a href="docs/assets/settings-window.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/assets/settings-window-dark.png">
      <img src="docs/assets/settings-window.png" width="760" alt="TopSwitch 切换行为，展开应用切换方向后可分别设置鼠标滚轮和触控板手势">
    </picture>
  </a>
</p>

## 安装与授权

支持 macOS 13 及以上版本，兼容 Apple Silicon 和 Intel Mac。

1. 下载并打开 [DMG 安装包](https://github.com/Gotit-zhx/top-switch/releases/latest)，将 **TopSwitch** 拖入「应用程序」，或使用 [Homebrew](docs/HOMEBREW.md#安装) 安装。
2. 首次打开时，按提示在系统设置中[授予辅助功能权限](docs/GUIDE.md#第一次使用)，然后点「开始使用」。
