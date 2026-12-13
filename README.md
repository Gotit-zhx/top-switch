<p align="center">
  <img src="docs/assets/app-icon.png" width="104" height="104" alt="TopSwitch 应用图标">
</p>

<h1 align="center">TopSwitch</h1>

<p align="center">
  <strong>把指针推到屏幕顶部，滚一下就切桌面、切应用。</strong><br>
  把平时闲着的 macOS 菜单栏变成顺手的切换区——用外接鼠标时，单手就能切来切去。
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><img src="https://img.shields.io/github/v/release/Gotit-zhx/top-switch?label=%E6%9C%80%E6%96%B0%E7%89%88&color=0EA5E9&style=flat-square" alt="最新版本"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-334155?style=flat-square" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%26%20Intel-334155?style=flat-square" alt="支持 Apple Silicon 与 Intel">
  <a href="LICENSE"><img src="https://img.shields.io/badge/%E5%85%8D%E8%B4%B9%E5%BC%80%E6%BA%90-MIT-16A34A?style=flat-square" alt="MIT 开源协议"></a>
  <img src="https://img.shields.io/badge/%E7%BA%AF%E5%8E%9F%E7%94%9F%20Swift-%E9%9B%B6%E7%AC%AC%E4%B8%89%E6%96%B9%E4%BE%9D%E8%B5%96-0284C7?style=flat-square" alt="纯原生 Swift 零第三方依赖">
  <img src="https://img.shields.io/badge/%E7%BA%AF%E6%9C%AC%E5%9C%B0%E8%BF%90%E8%A1%8C-%E9%9B%B6%E8%81%94%E7%BD%91-0F766E?style=flat-square" alt="纯本地运行">
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>直接下载安装包</strong></a> ·
  <a href="#看看效果">看看效果</a> ·
  <a href="#怎么安装">怎么安装</a> ·
  <a href="#第一次打开怎么用">第一次上手</a> ·
  <a href="docs/GUIDE.md">详细指南</a> ·
  <a href="#同系列小工具">同系列搭档</a> ·
  <a href="docs/README_EN.md">English</a>
</p>

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/overview-zh-Hans-dark.jpg">
  <img src="docs/assets/overview-zh-Hans-light.jpg" alt="TopSwitch 设置窗口与菜单栏卡片" width="100%">
</picture>

<br>

---

## 为什么会需要它？

用触控板的时候，三指一划就能在几个桌面之间切来切去；可一旦接上外接鼠标，这件事就忽然变麻烦了——要么抬手去按 `⌃ ← / →`，要么大老远挪去点调度中心；想在几个软件间切一下，也总得腾出手按 `⌘ Tab`。

**TopSwitch** 把平时一直空在屏幕最顶上的菜单栏利用了起来：指针往上一甩（不用对准任何图标），滚轮一拨就能切桌面，按住 `⌥ Option` 滚一下就能挑应用。

它安静地待在菜单栏里，不弹广告、不联网，也不会把你在网页或设计软件里正常的滚动截走。

---

## 看看效果

整个顶部菜单栏都是触发区，指针停在哪儿都能直接滚；鼠标滚轮和触控板双指滑动都支持。

<table>
  <tr>
    <td width="50%" align="center">
      <img src="docs/assets/demo-space-switch-zh.svg" alt="在菜单栏滚动切换桌面演示" width="100%">
      <br>
      <strong>直接滚动 · 切换左右桌面</strong><br>
      <sub>上滚 / 左滑去左桌面，下滚 / 右滑去右桌面；滑到最边上会自动停住，不会乱跳。</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/assets/demo-app-switch-zh.svg" alt="按住 Option 在菜单栏滚动切换应用演示" width="100%">
      <br>
      <strong>按住 <code>⌥ Option</code> 滚动 · 切换应用</strong><br>
      <sub>直接呼出系统原生的 <code>⌘ Tab</code> 切换栏，滚轮选好后松开确认，想反悔按 <code>Esc</code> 就取消。</sub>
    </td>
  </tr>
</table>

### 不用担心误触，也按你的手感来

很多人第一次听说「滚动切桌面」，最担心的就是：**平时刷长网页或者缩放大图，会不会一不小心就把桌面切走了？**

不会。TopSwitch 会看这一次滚动**是从哪里开始的**——只要你是从窗口里面起手滚的，就算滚着滚着指针不小心飘进了顶部菜单栏，它也会稳稳把滚动留给当前网页或画布，绝不乱切。

<p align="center">
  <img src="docs/assets/demo-smart-zone-zh.svg" alt="窗口内起滑防误触演示" width="68%">
  <br>
  <sub><strong>起手决定去向：</strong>在窗口内开始滚动时照常浏览内容；抬手后从菜单栏起手滚动，才触发切换。</sub>
</p>

除此之外，日常用得上的小细节也都备好了：

- **方向和按键都能按习惯改**：主界面收敛为清爽的 6 个标签页，常用垂直滚动开关一目了然，鼠标水平与触控板细分轴向收进二级「细分轴向…」弹层；喜欢直接滚动切应用、按住 `⌥` 切桌面的话，去「快捷键」页点一下「互换触发键」就行。
- **自带「试滑区」与步进微调**：去「灵敏度」页可以直接在虚线框里试滑，滑块配合精确步进器微调轻重与防连切间隔，调歪了还能一键「撤回调整」。
- **开会 / 远程桌面随时让路（支持白名单与拖放）**：点菜单栏图标可一键「临时暂停」5 / 15 / 30 / 60 分钟；「应用例外」支持直接拖入 `.app`，并可在「黑名单自动暂停」与「白名单仅对指定应用生效」之间自由切换。

### 轻量设计与性能防线

TopSwitch 不依赖任何第三方库，按常驻底层输入工具的标准打磨热路径：

- **纳秒级热路径零堆分配**：99%+ 窗口内常规滚动在独立高优先级 EventTap 线程内经 `os_unfair_lock` 快速放行（`-O` 实测菜单栏预过滤约 **10 ns/op**，核心识别器通过 `malloc_logger` 单测严格断言 **0 次堆内存分配**）。
- **按需监听与防自锁熔断**：常驻主 Tap 只订阅滚轮事件（日常打字/点击 0 Mach IPC 唤醒），仅在呼出应用切换栏瞬间启用交互 Tap，并内置 60 秒自动重启熔断保护。
- **纯 AppKit 菜单栏卡片**：日常点击菜单栏图标不拉起 SwiftUI 运行时，欢迎页动效与设置窗关闭即释放全部图层与视图对象，后台常驻极低资源占用。

> [!TIP]
> 想看详细的手感参数、免按键切应用或搭配 Mos / LinearMouse 的建议，可以翻 [使用指南](docs/GUIDE.md#试滑与灵敏度)。

---

## 怎么安装

支持 **macOS 13 及以上版本**，Apple Silicon（M 系列芯片）和 Intel Mac 都能直接用。

### 方式一：直接下载安装包（推荐大多数用户）

1. 打开 [**最新发布页**](https://github.com/Gotit-zhx/top-switch/releases/latest)，下载后缀为 `.dmg` 的安装包（例如 `TopSwitch-x.y.z.dmg`）。
2. 双击打开 `.dmg`，把里面的 **TopSwitch** 拖进「应用程序」文件夹。
3. 从「应用程序」或聚焦搜索里打开它就可以。

<details>
<summary><strong>第一次打开如果提示「无法验证开发者」怎么办？</strong></summary>

因为这是个人维护的免费开源小工具，没有购买 Apple 的付费公证服务，第一次打开时 macOS 可能会弹出安全提醒。

- 只要你是从本项目的 [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) 下载的，打开前可以顺手[核对一下 SHA-256 校验值](docs/HOMEBREW.md#安装包校验)。
- 确认来源无误后，可以按照 [Apple 官方说明](https://support.apple.com/zh-cn/102445)，在「系统设置 → 隐私与安全性」底部点「仍要打开」即可，只需要操作这一次。
- 如果系统明确提示「文件已损坏」或「有危害」，请不要强行打开，直接删掉并重新核对下载来源。

</details>

### 方式二：用 Homebrew 安装（如果你平时习惯用命令行）

> 建议先看一眼 [Cask 配置文件](Casks/topswitch.rb) 确认来源。如果本机 Homebrew 版本较旧、没有 `brew trust` 命令，跳过第二行即可。

```bash
brew tap gotit-zhx/top-switch https://github.com/Gotit-zhx/top-switch.git
brew trust --cask gotit-zhx/top-switch/topswitch
brew install --cask topswitch
```

需要升级或卸载时，可以参考 [Homebrew 安装与升级说明](docs/HOMEBREW.md)。

---

## 第一次打开怎么用

打开 TopSwitch 后，一分钟就能上手：

1. **先了解、先试滑，再授权也行**
   首次启动会展示带原生矢量动效的欢迎引导页，你完全可以先点「无需授权，先试试手势」，在试滑区体验手感。
2. **伴随式开启「辅助功能」权限**
   点引导窗里的「打开系统设置」，欢迎窗会自动收拢并贴靠在「系统设置」一侧（不遮挡列表），找到 **TopSwitch** 把开关打开即可；授权瞬间立即生效并给出完成反馈。
   - **macOS 27 及以上**：在「隐私与安全 → 设备控制和数据访问」里开启。
   - **较早版本 macOS**：在「隐私与安全性 → 辅助功能」里开启。
   - 如果列表里没看到 TopSwitch，直接把引导窗里的蓝色图标拖进列表，或者点列表底部的 `+` 手动选一下就行。
3. **把指针移到屏幕顶部滚一下**
   直接滚动切桌面，按住 `⌥ Option` 滚动切应用。如果你的 Mac 目前只有一个桌面，可以先试按住 `⌥` 切应用，或者先去调度中心点右上角 `+` 加一个桌面。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/onboarding-sheet-dark.png">
    <img src="docs/assets/onboarding-sheet.png" alt="TopSwitch 欢迎与辅助功能权限引导窗" width="440">
  </picture>
</p>

<details>
<summary>常用小技巧与诊断入口</summary>

- **滚了没反应？用内置「切换检查」一眼定位**：按住 **`⌥ Option` 点菜单栏图标**即可直达「切换检查」或一键复制诊断摘要，也可在「设置 → 通用 → 打开切换检查…」查看当前桌面数与系统快捷键状态。
- **开会或共享屏幕**：右键点菜单栏图标就能快速「临时暂停」，或把当前软件加入「应用例外」（设置页支持直接拖入 `.app` 与白名单模式）。
- **隐藏了菜单栏图标想找回设置？**：直接从「应用程序」或聚焦搜索再打开一次 TopSwitch，就能弹出设置窗口。

</details>

---

## 大家常问的问题

<details>
<summary><strong>为什么要开「辅助功能」权限？安全吗？会联网吗？</strong></summary>

macOS 规定，软件要想识别「你在菜单栏滚动了滚轮」并帮系统触发桌面/应用切换，就必须经过系统辅助功能授权。

TopSwitch **完全在你的电脑本地运行**：
- 不联网、不弹广告、没有使用统计，也不上报崩溃日志；
- 不保存你的打字内容、滚动轨迹、屏幕图像或应用使用历史；
- 代码全部开源，完整的数据与权限说明见 [安全与隐私](docs/SECURITY.md)。

</details>

<details>
<summary><strong>在菜单栏滚动切桌面没反应，最常见是什么原因？</strong></summary>

九成情况是下面两个原因之一，打开「设置 → 切换检查」就能一眼看出来：
1. **目前只有一个桌面**：打开调度中心，指针移到顶部点右上角 `+` 新建一个桌面就能切了。
2. **系统的桌面切换快捷键被关掉了**：TopSwitch 尊重你的系统快捷键设置，不会擅自帮你改开关。点检查页里的「打开键盘设置」，在「键盘快捷键 → 调度中心」里勾选「向左移动一个空间」和「向右移动一个空间」即可。

</details>

<details>
<summary><strong>我同时在用 Mos、LinearMouse 这类平滑滚动软件，会冲突吗？</strong></summary>

平时大多可以和平共处。不过这类工具可能会针对不同软件单独修改滚动方向或惯性，如果发现只在某一个软件里方向反了或一拨连切两个桌面，先检查那个软件在平滑滚动工具里有没有单独规则，再在 TopSwitch 的「灵敏度」里微调「滚轮切换间隔」即可。详见 [使用指南](docs/GUIDE.md#搭配-linearmousemos-等平滑滚动工具)。

</details>

<details>
<summary><strong>用远程桌面或玩全屏游戏时，不想让它触发怎么办？</strong></summary>

切到那个软件后，右键点顶部菜单栏的 TopSwitch 图标，选「将…添加到例外」就行。以后只要你在那个软件里，TopSwitch 就会自动休眠；切回其他软件时又自动恢复。

</details>

---

## 同系列小工具

TopSwitch 和 [**DockFlip**](https://github.com/Gotit-zhx/dock-flip) 是同一系列的两款免费开源 macOS 小工具——**一个管屏幕顶部，一个管屏幕底部**。它们彼此完全独立，只装一个完全没问题；搭在一起用，刚好把屏幕上下两条平时用得很少的边缘都盘活，单手用鼠标时会顺手很多。

<p align="center">
  <img src="docs/assets/series-companion-zh.svg" alt="TopSwitch 与 DockFlip 屏幕上下边缘搭档示意" width="100%">
</p>

| 小工具 | 负责位置 | 顺手做什么 | 获取 |
| --- | --- | --- | --- |
| **TopSwitch**（本仓库） | 屏幕顶部 · 菜单栏 | 指针移到菜单栏直接滚轮切桌面，按住 `⌥ Option` 滚动切应用 | [下载最新版](https://github.com/Gotit-zhx/top-switch/releases/latest) |
| [**DockFlip**](https://github.com/Gotit-zhx/dock-flip) | 屏幕底部 · 程序坞 | 再点一下前台应用的程序坞图标，藏起应用或收放窗口 | [项目主页](https://github.com/Gotit-zhx/dock-flip) · [下载](https://github.com/Gotit-zhx/dock-flip/releases/latest) |

---

## 反馈与更多文档

用着不顺手、遇到奇怪的 Bug，或者有想加的功能，随时欢迎来聊。你既可以直接点下面的链接，也可以在软件里的 [**设置 → 关于**](docs/assets/about.png) 一键打开对应表单（表单在 GitHub 上公开可见，记得别留邮箱、真实姓名或私人路径）：

- [提问或咨询怎么设置](https://github.com/Gotit-zhx/top-switch/issues/new?template=question.md)
- [提一个功能想法](https://github.com/Gotit-zhx/top-switch/issues/new?template=feature_request.md)
- [报告遇到的问题](https://github.com/Gotit-zhx/top-switch/issues/new?template=bug_report.md)
- [看看大家提过的问题](https://github.com/Gotit-zhx/top-switch/issues)

<p align="center">
  <a href="docs/GUIDE.md">使用指南</a> ·
  <a href="docs/README.md">文档目录</a> ·
  <a href="docs/HOMEBREW.md">Homebrew 与升级</a> ·
  <a href="docs/SECURITY.md">安全与隐私</a> ·
  <a href="docs/CHANGELOG.md">更新日志</a> ·
  <a href="docs/CONTRIBUTING.md">参与贡献</a>
</p>

<p align="center">
  <sub>由 <a href="https://github.com/Gotit-zhx">@Gotit-zhx</a> 开发并开源 &nbsp;·&nbsp; <a href="LICENSE">MIT 协议</a></sub>
</p>
