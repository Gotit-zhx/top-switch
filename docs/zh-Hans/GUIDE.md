# TopSwitch 使用指南

[中文主页](README.md) · [官方网站](https://gotit-zhx.github.io/top-switch/zh/) · [文档目录](../README.md) · [常见问题](FAQ.md) · [Homebrew 与校验](HOMEBREW.md) · [安全与隐私](SECURITY.md) · [English](../GUIDE.md)

[安装](#安装) · [首次使用](#首次使用) · [菜单栏与通用设置](#菜单栏与通用设置) · [切换桌面与应用](#切换桌面与应用) · [方向与快捷键](#方向触发键与快捷键) · [试滑与灵敏度](#试滑与灵敏度) · [暂停与应用例外](#临时暂停与应用例外) · [反馈](#排查与反馈)

---

## 安装

支持 **macOS 13 及以上版本**（Apple Silicon 与 Intel 通用）。

- **直接下载**：从 [GitHub Releases](https://github.com/Gotit-zhx/top-switch/releases/latest) 下载最新 `.dmg`，将 **TopSwitch.app** 拖入「应用程序」，从「应用程序」或聚焦搜索打开。
- **Homebrew**：通过 [`Gotit-zhx/homebrew-tap`](https://github.com/Gotit-zhx/homebrew-tap) 一行安装（与 [`Casks/topswitch.rb`](../../Casks/topswitch.rb) 同步）：

```bash
brew install --cask gotit-zhx/tap/topswitch
```

> [!NOTE]
> TopSwitch 使用项目自签名证书发布，未经 Apple 公证。首次打开若遇拦截提醒，请参考[安装包校验](HOMEBREW.md#安装包校验)与 [Apple 官方说明](https://support.apple.com/zh-cn/102445)。

---

## 首次使用

TopSwitch 需要 macOS **辅助功能**权限以识别菜单栏滚动并触发桌面或应用切换。未授权前仅显示欢迎窗口，菜单栏图标、设置与快捷键暂不可用。

1. 从「应用程序」打开 **TopSwitch**。
2. 点击「前往系统设置授权」（或按回车），系统设置旁会出现引导卡。
3. 打开列表中 **TopSwitch** 旁的开关。若列表中未出现，可将引导卡中的 TopSwitch 一行拖入列表，或点 `+` 从「应用程序」添加后再开启开关。
4. 看到「权限已开启」后点「开始使用」（如之前暂停过总开关，先点「恢复运行」）。
5. 在顶部菜单栏任意位置滚动即可切换桌面；按住 `⌥ Option` 滚动选择应用，松开确认（只有一个桌面时也可直接测试应用切换）。

<p align="center">
  <a href="../assets/onboarding-sheet.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="../assets/onboarding-sheet-dark.png">
      <img src="../assets/onboarding-sheet.png" width="480" alt="TopSwitch 欢迎窗口与前往系统设置授权按钮">
    </picture>
  </a>
</p>

> [!NOTE]
> - **未出现引导卡？** 重新点击「前往系统设置授权」，或手动打开「系统设置 → 隐私与安全性 → 辅助功能」（macOS 27 及以上为「设备控制和数据访问」）。
> - **关闭欢迎窗口**：未授权时关闭窗口、按 `⌘W` 或按 `Esc` 会退出 TopSwitch。
> - **权限变化**：授权后后续启动跳过引导页。若日后撤回权限，TopSwitch 会停止监听并回到欢迎窗口；重新授权后按原有偏好恢复。

---

## 菜单栏与通用设置

- **左键点按**：暂停或恢复 TopSwitch、打开「设置…」（`⌘,`）或「退出 TopSwitch」（`⌘Q`）；监听中断时可选择「重新启动监听」。
- **右键点按**（或 `Control + 点按`）：开启定时暂停、调整当前应用的例外规则、打开「管理应用例外…」或打开「关于 TopSwitch」。
- **按住 `⌥ Option` 点按**：打开「切换检查…」查看各屏幕桌面与系统快捷键，或选择「复制诊断摘要」。

默认打开设置的全局快捷键为 **`⌃⌥⌘,`**。若隐藏了菜单栏图标且停用了快捷键，从「应用程序」或聚焦搜索重新打开 TopSwitch 即可进入设置。

手动调整设置窗口高度后，较长列表会在所选高度内滚动；内容短于该高度时窗口会自动缩小。切换页签或界面语言会重新计算窗口尺寸。

在「设置 → 通用」中可以：
- 启用或暂停 TopSwitch、切换中英文界面、进入「切换检查」、开启「登录时打开」。
- 配置打开设置的全局快捷键。
- 独立开关「在菜单栏中显示图标」与「在程序坞中显示图标」（关闭菜单栏图标后，「通用」左下角会出现「退出 TopSwitch」按钮；开启程序坞图标后，TopSwitch 也会出现在 `⌘Tab` 切换栏中）。

<p align="center">
  <a href="../assets/settings-window.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="../assets/settings-window-dark.png">
      <img src="../assets/settings-window.png" width="560" alt="TopSwitch 切换行为设置">
    </picture>
  </a>
</p>

---

## 切换桌面与应用

将指针移至目标显示器的顶部菜单栏即可滚动——**整条菜单栏全宽有效**，无需对准 TopSwitch 图标。

| 默认手势 | 效果 |
| --- | --- |
| 滚轮向上，或触控板双指向左滑 | 切换至左侧相邻桌面 |
| 滚轮向下，或触控板双指向右滑 | 切换至右侧相邻桌面 |
| 从窗口内开始滚动，中途移入菜单栏 | 继续滚动原窗口；停下后在菜单栏重新起滑才会切换 |

- 位于最左或最右桌面时，继续向外滚动会停留在当前桌面，不循环跳转。
- 全屏应用或自动隐藏菜单栏场景下，将指针贴至屏幕最顶边后再滚动即可。
- 有级滚轮优先使用系统原始增量；搭配平滑滚动软件时如方向或步长不一致，见[第三方工具排查](FAQ.md#第三方工具与常见场景)。
- 多显示器环境下按指针所在屏幕识别菜单栏；刚插拔或重排显示器后，可在「切换检查」核对各屏状态。

### 切换应用

按住 **`⌥ Option`** 并在菜单栏滚动，即可唤出 macOS 原生 `⌘Tab` 切换栏。保持按住 `⌥ Option` 可继续滚动选择——切换栏打开后指针移出菜单栏也可继续操作。

- **确认**：松开 `⌥ Option`，或直接点击切换栏中的图标。
- **取消**：按 `Esc`（默认）。确认或取消后，同次手势的惯性余滑会被忽略。
- **免按键模式**：在「设置 → 切换行为」选「互换触发键」即可免按键滚轮选应用；停止滚动约 `0.85 s` 后自动确认，也可按回车或点击图标立即确认。
- **中途输入**：按 `W`、`S` 等普通字母键时，会自动取消选择并将按键原样放行。

> [!NOTE]
> macOS 原生 `⌘Tab` 切换栏打开期间，按 `Q` 会退出当前选中应用、按 `H` 会隐藏该应用，这属于系统原生行为。若准备返回打字，请先按 `Esc` 取消并松开修饰键。

---

## 方向、触发键与快捷键

在「设置 → 切换行为」中可分别开关「切换桌面」与「切换应用」。点击对应行的「方向…」，可分别反转鼠标滚轮与触控板的水平、垂直方向。

点击各行右侧按键框可更换触发方式或录制组合键（录制中按 `Esc` 取消）：
- **桌面与应用触发键**：可选「直接滚动」、单个修饰键、修饰键组合（按住所需修饰键并全部松开即保存）或「互换触发键」。两项同时开启时需使用不同触发键。
- **临时跳过切换**：开始滚动前按住跳过键，可将本次滚动放行给下方窗口。包含该跳过键的触发组合都会被跳过（例如设为 `⌥` 时，`⌥` 与 `⌃⌥` 均跳过）；请选择不含该键的触发键或[调整跳过键](FAQ.md#触发键冲突怎么处理)。
- **取消应用切换**：默认 `Esc`，仅接受单个非修饰键（不可设为 `Tab`、`Q`、`H` 或回车）。
- **打开设置的快捷键**：在「设置 → 通用」点击按键框即可录制新组合（停用状态下录制会自动启用）。按 `Delete` 或点「清除」可清空；若新组合已被占用则保留原设置。

点击「通用」底部的「恢复默认设置…」并确认后，会恢复默认快捷键与灵敏度、重新启用切换、**清空应用例外并结束定时暂停**。登录项与辅助功能权限保持不变。

---

## 试滑与灵敏度

前往「设置 → 灵敏度」，在「手势试用」中选择「桌面切换」或「应用切换」，把指针移入虚线框内滚动。**无需按触发键，也不会切走当前桌面**（暂停 TopSwitch 期间同样可试用）。点击右上角复位箭头可重新测试。

<p align="center">
  <a href="../assets/sensitivity.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="../assets/sensitivity-dark.png">
      <img src="../assets/sensitivity.png" width="560" alt="TopSwitch 手势试用与灵敏度设置">
    </picture>
  </a>
</p>

| 参数 | 默认值 | 调整参考 |
| --- | --- | --- |
| **滑动触发距离** | `22 pt` | 范围 `8–60 pt`。轻触易误切可调大（如 `32 pt`）；常提示滑动距离不足可调小（如 `16 pt`）。 |
| **滚轮切换间隔** | `250 ms` | 范围 `100–600 ms`。滚轮一格连跳多桌面可调大（如 `350 ms`）；需要更快连续切换可调小。 |
| **切换桌面时阻止窗口滚动** | 开启 | 关闭后，切换桌面的滚动事件也会传给下方窗口；切换应用时仍消耗滚动事件以防页面滚动。 |

拖动滑块立即生效，点数值旁上下箭头可按 `1 pt` 或 `10 ms` 微调。点击「撤回调整」恢复打开窗口前的数值，点击「还原灵敏度」恢复为 `22 pt` / `250 ms`。

---

## 临时暂停与应用例外

按场景选择对应的暂停方式：

| 场景 | 操作方式 | 恢复时机 |
| --- | --- | --- |
| 跳过单次滚动 | 滚动时按住已配置的「临时跳过切换」键 | 松开跳过键后立即恢复 |
| 会议或共享屏幕 | 右键菜单栏图标 →「临时暂停」→ 5 / 15 / 30 / 60 分钟 | 倒计时结束自动恢复，或点「立即恢复」 |
| 远程桌面、演示或全屏游戏 | 切至该应用，右键菜单栏图标 →「将…添加到例外」 | 离开该应用后自动恢复 |
| 长时间停用 | 在菜单栏选「暂停 TopSwitch」，或在「通用」关闭总开关 | 手动重新启用（重启后保持关闭） |

在「设置 → 应用例外」中，两种范围模式共用同一份列表：

<p align="center">
  <a href="../assets/exceptions.png">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="../assets/exceptions-dark.png">
      <img src="../assets/exceptions.png" width="560" alt="TopSwitch 应用例外设置">
    </picture>
  </a>
</p>

| 范围模式 | 列表中的应用 | 不在列表中的应用 |
| --- | --- | --- |
| **在列表中停用（默认）** | 暂停切换 | 正常切换 |
| **仅在列表中启用** | 允许切换 | 暂停切换（列表为空时全部暂停） |

可添加最近使用的应用、拖入一个或多个 `.app`，或按 `⌘N`（「添加应用…」）从磁盘选取；点减号移除。列表超过 5 项时可按名称或标识搜索。TopSwitch 按应用 Bundle 标识匹配。

> [!NOTE]
> 临时暂停与应用例外同时生效：若当前前台应用位于停用范围，提前结束定时暂停后，该应用内仍保持暂停切换。

---

## 排查与反馈

遇到桌面切换诊断、系统快捷键、Mos / LinearMouse 兼容或登录项问题，请查看[常见问题与排查（FAQ）](FAQ.md)。

可在[「设置 → 关于」](../assets/about.png)（或右键菜单栏图标 →「关于 TopSwitch」）中反馈，或直接访问 GitHub（Issue 公开可见，提交前请遮盖个人隐私）：

- [使用提问](https://github.com/Gotit-zhx/top-switch/issues/new?template=question.yml) · [功能建议](https://github.com/Gotit-zhx/top-switch/issues/new?template=feature_request.yml) · [报告问题](https://github.com/Gotit-zhx/top-switch/issues/new?template=bug_report.yml) · [浏览 Issues](https://github.com/Gotit-zhx/top-switch/issues)

---

**同系列应用**：[**DockFlip**](https://github.com/Gotit-zhx/dock-flip) 支持点按前台程序坞图标隐藏、最小化或循环切换窗口，并在调度中心右键关闭预览。[下载 DockFlip](https://github.com/Gotit-zhx/dock-flip/releases/latest) · [文档目录](../README.md) · [@Gotit-zhx](https://github.com/Gotit-zhx) · [MIT 协议](../../LICENSE)
