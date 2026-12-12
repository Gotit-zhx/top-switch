<p align="center">
  <img src="docs/assets/app-icon.png" width="96" height="96" alt="">
</p>
<h1 align="center">TopSwitch</h1>
<p align="center">
  <strong>在菜单栏滚动，切换桌面或应用。</strong><br>
  <sub>macOS 13+ &nbsp; · &nbsp; Apple Silicon &amp; Intel &nbsp; · &nbsp; <a href="LICENSE">MIT</a> &nbsp; · &nbsp; <a href="docs/README_EN.md">English</a></sub>
</p>
<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>下载最新版</strong></a> ·
  <a href="#安装">Homebrew</a> ·
  <a href="docs/GUIDE.md">使用指南</a> ·
  <a href="#帮助与反馈">反馈</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/overview-zh-Hans-dark.jpg">
  <img src="docs/assets/overview-zh-Hans-light.jpg" alt="TopSwitch 的桌面切换设置与菜单栏卡片" width="100%">
</picture>

## 把指针移到屏幕顶部

从菜单栏的任意位置开始滚动，不用对准图标。从窗口内开始的滚动会留在原窗口。

| 默认操作 | 效果 |
| --- | --- |
| 滚动鼠标滚轮，或在触控板上双指滑动 | 切到相邻桌面，到达边界后停下 |
| 按住 `⌥ Option` 滚动 | 用系统的 `⌘ Tab` 切换栏选择应用，松开确认 |
| 选择应用时按 `Esc` | 取消切换，留在原应用 |

在「灵敏度」里[试滑和撤回调整](docs/GUIDE.md#试滑与灵敏度)。使用远程桌面时，可以[为应用添加例外](docs/GUIDE.md#临时暂停和应用例外)，或从菜单栏临时暂停。

<details>
<summary>查看操作演示</summary>

<p align="center">
  <img src="docs/assets/demo-space-switch.svg" width="48%" alt="切换桌面">
  <img src="docs/assets/demo-app-switch.svg" width="48%" alt="切换应用">
</p>
</details>

## 安装

**Homebrew**　核对 [Cask](Casks/topswitch.rb) 的来源后再授予信任。旧版 Homebrew 不支持 `brew trust` 时跳过第二行。

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust --cask gotit-zhx/top-switch/topswitch
brew install --cask topswitch
```

**手动安装**　从[最新发布页](https://github.com/Gotit-zhx/top-switch/releases/latest)下载 DMG，把 `TopSwitch.app` 拖入「应用程序」。安装包使用项目自签名证书，未经 Apple 公证。打开前请[核对 SHA-256](docs/HOMEBREW.md#安装包校验)。若提示文件损坏或有害，请停止打开并参考 [Apple 的说明](https://support.apple.com/zh-cn/102445)。

## 快速上手

1. 从「应用程序」打开 TopSwitch。授权前可以先试试手势。
2. 点「打开系统设置」，按[引导](docs/assets/onboarding-sheet.png)开启辅助功能权限，用于识别菜单栏滚动和触发系统切换。macOS 27 及以上版本在「设备控制和数据访问」中管理。
3. 在菜单栏滚动试试。切换桌面需要至少两个桌面。若没有反应，按 `⌃⌥⌘,` 打开设置，在「切换检查」查看桌面和系统快捷键。

## 帮助与反馈

[使用提问](https://github.com/Gotit-zhx/top-switch/issues/new?template=question.md) · [功能建议](https://github.com/Gotit-zhx/top-switch/issues/new?template=feature_request.md) · [报告问题](https://github.com/Gotit-zhx/top-switch/issues/new?template=bug_report.md) · [查看已有问题](https://github.com/Gotit-zhx/top-switch/issues)

在[「设置 → 关于」](docs/assets/about.png)也能打开这三份反馈表单。TopSwitch 在本机处理输入，点按链接才会在浏览器中打开 GitHub。反馈公开可见，请移除个人信息。

[安装与升级](docs/HOMEBREW.md) · [安全与隐私](docs/SECURITY.md) · [更新日志](docs/CHANGELOG.md) · [参与贡献](docs/CONTRIBUTING.md) · [文档目录](docs/README.md) · [原生界面](docs/qa/native-appearance.md)

---

**[DockFlip](https://github.com/Gotit-zhx/dock-flip)**　再点一下程序坞图标，隐藏应用或最小化窗口。

<sub>开发者 <a href="https://github.com/Gotit-zhx">@Gotit-zhx</a> &nbsp;·&nbsp; <a href="LICENSE">MIT License</a></sub>
