<p align="center">
  <img src="docs/assets/app-icon.png" width="104" height="104" alt="TopSwitch 应用图标">
</p>

<h1 align="center">TopSwitch</h1>

<p align="center">
  在菜单栏滚动切桌面，按住 ⌥ 滚动切应用。
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><img src="https://img.shields.io/github/v/release/Gotit-zhx/top-switch?label=%E6%9C%80%E6%96%B0%E7%89%88&color=0EA5E9&style=flat-square" alt="最新版本"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-334155?style=flat-square" alt="macOS 13+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/%E5%85%8D%E8%B4%B9%E5%BC%80%E6%BA%90-MIT-16A34A?style=flat-square" alt="MIT 开源协议"></a>
</p>

<p align="center">
  <a href="https://github.com/Gotit-zhx/top-switch/releases/latest"><strong>下载</strong></a> ·
  <a href="#看看效果">界面与功能</a> ·
  <a href="#怎么安装">安装</a> ·
  <a href="docs/GUIDE.md">使用指南</a> ·
  <a href="docs/README_EN.md">English</a>
</p>

<p align="center">
  <a href="docs/assets/settings-window.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/assets/settings-window-dark.png">
      <img src="docs/assets/settings-window.png" width="860" alt="TopSwitch 切换行为，展开应用切换方向后可分别设置鼠标滚轮和触控板手势">
    </picture>
  </a>
</p>

## 看看效果

指针放在菜单栏的任意位置，滚动鼠标滚轮或用双指滑动。按住 `⌥ Option` 滚动时，松开按键就能切到选中的应用，按 `Esc` 取消。

<table>
  <tr>
    <th width="50%" align="center">试滑与灵敏度</th>
    <th width="50%" align="center">应用例外</th>
  </tr>
  <tr>
    <td width="50%" align="center" valign="middle">
      <a href="docs/assets/sensitivity.png">
        <picture>
          <source media="(prefers-color-scheme: dark)" srcset="docs/assets/sensitivity-dark.png">
          <img src="docs/assets/sensitivity.png" width="420" alt="手势试用区显示向左切换一次，下方可调节滑动距离和滚轮间隔">
        </picture>
      </a>
    </td>
    <td width="50%" align="center" valign="middle">
      <a href="docs/assets/exceptions.png">
        <picture>
          <source media="(prefers-color-scheme: dark)" srcset="docs/assets/exceptions-dark.png">
          <img src="docs/assets/exceptions.png" width="420" alt="在地图、预览和照片中停用切换，保留其他应用的切换行为">
        </picture>
      </a>
    </td>
  </tr>
</table>

- **滚动方向**　打开「切换行为」里的「方向…」，分别设置鼠标和触控板的横向、纵向操作。桌面和应用可以使用不同的方向。
- **试滑**　在「灵敏度」里调节滑动距离和滚轮间隔，直接在上方试滑。试用区只显示切换结果，当前桌面保持不变。
- **应用例外**　把应用拖进列表，选择在这些应用中停用，或只在这些应用中启用。

在窗口内开始的滚动会继续交给当前窗口，即使指针随后移到菜单栏。抬手后从菜单栏重新滚动即可切换。[了解手势设置](docs/GUIDE.md#试滑与灵敏度)

<details>
<summary>查看操作动画示意</summary>

<table>
  <tr>
    <td width="33%" align="center">
      <img src="docs/assets/demo-space-switch-zh.svg" width="100%" alt="切换桌面"><br>
      <sub>切换桌面</sub>
    </td>
    <td width="33%" align="center">
      <img src="docs/assets/demo-app-switch-zh.svg" width="100%" alt="切换应用"><br>
      <sub>切换应用</sub>
    </td>
    <td width="33%" align="center">
      <img src="docs/assets/demo-smart-zone-zh.svg" width="100%" alt="从窗口内开始滚动"><br>
      <sub>从窗口内开始滚动</sub>
    </td>
  </tr>
</table>

</details>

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

未授权时只有欢迎窗口。关闭这个窗口会退出 TopSwitch。

<p align="center">
  <a href="docs/assets/onboarding-sheet.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/assets/onboarding-sheet-dark.png">
      <img src="docs/assets/onboarding-sheet.png" width="480" alt="TopSwitch 欢迎窗口与前往系统设置授权按钮">
    </picture>
  </a>
</p>

1. 点「前往系统设置授权」或按回车。
2. 在权限列表里打开 **TopSwitch** 的开关。没看到它时，把指引卡里写着 TopSwitch 的那一行拖进列表，或点 `+` 添加应用，再打开开关。
3. 看到「权限已开启」后点「开始使用」。如果之前关了总开关，先点「恢复运行」。
4. 在菜单栏滚动切换桌面，按住 `⌥ Option` 滚动切换应用，松开确认。只有一个桌面时可以先试切换应用。

授权后才能使用菜单栏、设置和全局快捷键。撤销权限后，TopSwitch 会停止监听，关闭设置窗口，隐藏图标并返回授权引导。[查看手动授权步骤](docs/GUIDE.md#第一次使用)

### 菜单栏操作

- **点按图标**可暂停或恢复 TopSwitch、打开「设置…」（`⌘,`）或「退出 TopSwitch」（`⌘Q`）。监听中断时可选「重新启动监听」。
- **右键**或按住 `Control` 点按图标，可选「临时暂停」、调整当前应用的切换规则、进入「管理应用例外…」或「关于 TopSwitch」。
- **按住 `⌥ Option` 点按图标**，可选「切换检查…」或「复制诊断摘要」。

默认按 `⌃⌥⌘,` 可打开设置。隐藏菜单栏图标后，也可以从「应用程序」或聚焦搜索重新打开 TopSwitch。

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

在「设置 → 通用」点「切换检查」，查看当前屏幕的桌面数量和系统快捷键。

1. **目前只有一个桌面**：打开调度中心，指针移到顶部点右上角 `+` 新建一个桌面就能切了。
2. **系统的桌面切换快捷键被关掉了**：TopSwitch 尊重你的系统快捷键设置，不会擅自帮你改开关。点检查页里的「打开键盘设置」，在「键盘快捷键 → 调度中心」里勾选「向左移动一个空间」和「向右移动一个空间」即可。

</details>

<details>
<summary><strong>我同时在用 Mos、LinearMouse 这类平滑滚动软件，会冲突吗？</strong></summary>

平时大多可以和平共处。不过这类工具可能会针对不同软件单独修改滚动方向或惯性，如果发现只在某一个软件里方向反了或一拨连切两个桌面，先检查那个软件在平滑滚动工具里有没有单独规则，再在 TopSwitch 的「灵敏度」里微调「滚轮切换间隔」即可。详见 [使用指南](docs/GUIDE.md#搭配-linearmousemos-等平滑滚动工具)。

</details>

<details>
<summary><strong>用远程桌面或玩全屏游戏时，不想让它触发怎么办？</strong></summary>

在默认的「在列表中停用」模式下，切到目标应用，右键点菜单栏图标，选「将…添加到例外」。如果用的是「仅在列表中启用」，选「停止在…中切换」就能把它移出允许列表。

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

你可以使用下面的链接，也可以在 [**设置 → 关于**](docs/assets/about.png) 的「反馈」菜单里选择对应表单。GitHub 上的反馈公开可见，请勿填写邮箱、真实姓名或私人路径。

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
