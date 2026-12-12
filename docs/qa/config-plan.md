# 快捷键、偏好与语言场景设计

> 下文的表现和代码位置记录优化前的 1.1.4（`ebdcae2`）。当前结果见[优化复测](report.md)。

依据 [使用指南](../GUIDE.md) 第 3–6 节、[1.1.3 与 1.1.4 的变更说明](../CHANGELOG.md) 以及录制器的中英文提示。优先检查用户修改一项后，其他操作是否仍然可达，重开后是否与刚才一致。

C01–C25 在独立进程内使用随机命名的临时偏好域，结束时删除该域。下表的“重读”指从同一偏好域新建设置模型，模拟应用重新读取偏好。系统快捷键占用通过注入清单模拟。C23–C25 在测试副本中直接把内存中的按键交给本地录制器处理，不向系统投递事件，也不注册全局热键。C26–C27 另查视图与会话代码，不能据此断言系统已实际响应。

| ID | 场景与步骤 | 合理表现及判据 |
| --- | --- | --- |
| C01 | 空偏好启动，核对功能开关、手感、图标、快捷键和语言 | 两种切换可用，直接滚切桌面，按 ⌥ 滚切应用。22 pt、250 ms、拦截开启、Esc 取消、⌃⌥⌘, 打开设置，状态栏可见，Dock 隐藏，跟随系统 |
| C02 | 新用户依次仅反转桌面的鼠标上下、左右、触控板上下、左右，每次重读 | 同一轴的应用方向在修改前后及重读后都保持原样 |
| C03 | 反过来只修改应用的四个方向，逐次重读 | 桌面方向不变，应用改动保存 |
| C04 | 载入旧版整组反转，两轴存在局部覆盖，应用有一个显式偏好 | 首次按旧值继承，已显式单独设置的轴优先 |
| C05 | 旧版鼠标方向迁移成功后，用户只改桌面方向，再重读 | 既有应用方向仅迁移一次，此后独立 |
| C06 | 自定义语言、图标、手感、总开关和按键，仅重置快捷键再重读 | 只恢复按键和全局快捷键开关，保留其余个性化选择 |
| C07 | 有旧版偏好时修改多项，恢复全部默认，再重读 | 恢复全部应用内偏好，旧版方向不再覆盖 |
| C08 | 互换默认触发键，重读，再互换 | 两次互换可还原，跳过键及取消键不受影响 |
| C09 | 清空取消键和设置热键，关闭全局热键，再重读 | 仍为空且停用，不自动复活 |
| C10 | 调至灵敏度和冷却的低、高端点并重读，再读取越界但有限的旧值 | 快照和显示一致，限于 8–60 pt、100–600 ms |
| C11 | 模拟异常偏好，阈值和冷却时间都写入 NaN，仅读模型 | 交给界面的数值应有效且在范围内，可安全舍入显示 |
| C12 | 枚举四个修饰键组成的 16 种组合，附加 Caps Lock 和 Fn 标志，检查双触发冲突 | 额外状态键不污染组合，同键含双空应阻止，不同组合仍可用 |
| C13 | 穷举非空触发键、跳过键，按触发键滚动，分别检查先设触发和先设跳过两种顺序 | 若跳过键会完全拦住触发键，应在保存前阻止。无此影响的不同组合仍可用 |
| C14 | 应用切换禁用时将桌面也设为 ⌥，随后恢复应用切换，再重读 | 不应同时保存两个已启用却无法区分的操作。可以要求用户先解决冲突 |
| C15 | 把取消按键设为单个修饰键、Tab、Q、H，再试 Esc 和退格 | 保留原生操作，允许 Esc、退格，冲突有文字解释 |
| C16 | 用裸字母、Shift 加字母、F1–F12 及常见系统保留组合录制全局热键 | 保护打字与常见系统操作，未占用的功能键可用 |
| C17 | 注入占用默认设置热键的系统操作，对比空清单和其他修饰键 | 精确命中才拒绝，并指出被哪个操作占用 |
| C18 | 依次选择英文、简体中文、跟随系统并重读 | 设置页与冲突原因按当前语言显示，恢复跟随系统后取消覆盖 |
| C19 | 系统语言分别为中文地区变体、英文地区变体、无支持资源的语言及空列表 | 按项目规定匹配第一首选语言，缺失时回退英文 |
| C20 | 读取不再支持的语言偏好，检查内置语言选项 | 回退跟随系统，可通过 English、简体中文自称找回入口 |
| C21 | 中英文切换后检查直接滚动提示、冲突消息和隐藏图标提示 | 0.85 秒、真实组合键、冲突操作名均可读，不残留占位符 |
| C22 | 切换总开关、两项功能开关及拦截开关，再重读 | 快照即时反映每次改动，重读后保持 |
| C23 | 录制桌面、应用、跳过及全局热键时按 Esc | 退出录制，保留旧值，恢复全局热键回调 |
| C24 | 取消应用切换键已有自定义值，再次录制时按 Esc | 遵循页脚“按 Esc 取消”，旧值保留。若要允许录入 Esc，应明确给出例外及另一种退出方式 |
| C25 | 连续按住 ⌃ 和 ⇧ 再依次松手，接着尝试录入已分配的 ⌥ | 记录同时按住的组合，拒绝冲突并保留上次有效值 |
| C26 | 全局按键仍有键值，但已被关闭或注册失败，再看隐藏状态栏图标的提示 | 仅显示可用的找回方式，明确双击应用或聚焦搜索 |
| C27 | 应用设为直接滚动，尝试把 Return 或小键盘 Enter 设为取消键 | 同一按键不应既承诺确认又无提示地改成取消，需拦截或明确说明优先级 |

## 执行记录

针对 `ebdcae2` 的隔离测试副本，C01–C25 两轮均为 **19 项通过、6 项不符合预期**。C26、C27 的代码复核分别对应总方案的 V04/V05 和 E21，未重复计入这 25 项。每行的“否”只指本行验证到的范围。自动用例见 [ConfigScenarios.swift](../../Tests/Experience/ConfigScenarios.swift) 和 [RecorderProbe.swift](../../Tests/Experience/RecorderProbe.swift)。

| ID | 当前表现 | 最合理的体验 | 是否修改 |
| --- | --- | --- | --- |
| C01 | 空偏好下两功能开启，按键、22 pt、250 ms、拦截、图标、语言均与说明一致 | 首次使用能照指南直接操作 | 否 |
| C02 | 只反转桌面时应用暂时不变，重读后四条轴分别跟着反转，独立性检查 0/4 通过 | 应用方向始终保留原值 | **是**，同 C05 |
| C03 | 仅调应用方向，四条轴逐一重读都与桌面独立 | 保持双向隔离 | 否 |
| C04 | 旧偏好首次读入时桌面四轴为开、关、开、开，应用为开、关、关、开 | 保留明确选择，缺失值首次继承 | 否 |
| C05 | 旧版鼠标反转迁移后关闭桌面上下反转，重读将应用上下反转也关了 | 已迁移的应用方向固定下来，只由应用页修改 | **是**，同 C02 |
| C06 | 只重置键位会恢复热键开关及默认绑定，暂停、手感、图标、语言和方向留存 | 保留其他个性化配置 | 否 |
| C07 | 全部重置后再读，与新用户偏好一致，旧方向不再干扰 | 用户确认重置后恢复默认 | 否，操作前确认另见 U17 |
| C08 | 第一次互换后变成按 ⌥ 切桌面、直接滚切应用，再互换后快照还原 | 一键可逆，不影响取消和跳过 | 否 |
| C09 | 取消键及设置键均保持空值，全局热键仍停用 | 不悄悄恢复已清空的键 | 否 |
| C10 | 端点在快照与重读中一致，200 pt 和 −1 s 被限制为 60 pt 和 100 ms | 有限数值在允许范围内 | 否 |
| C11 | 异常偏好读出的两项仍是 NaN。显示时转为整数有崩溃风险，本次仅读模型 | 遇到不可显示的数值就回退 22 pt、250 ms | **是**，异常数据保护 |
| C12 | 16×16 组桌面和应用触发键的冲突判断与预期一致，Caps Lock 和 Fn 不污染修饰键 | 只拦截会争用同一操作的组合 | 否 |
| C13 | 225 对非空触发键与跳过键中有 50 对漏报。例如按 ⌃⌥ 触发时也满足 ⌥ 跳过，结果放行 | 任何录入顺序都应提前指出是哪个跳过键让操作失效 | **是**，同时修改两种录入顺序的校验 |
| C14 | 应用停用时桌面能改成 ⌥，重启用后两个 ⌥ 都被保存。快捷键页能报冲突，滚动时应用路径优先 | 打开开关时直接指出冲突，允许选择新键或撤回启用 | **是** |
| C15 | 纯修饰键、Tab、Q、H 被拒并附理由，Esc 和退格可用 | 不覆盖原生退出、隐藏和步进 | 否 |
| C16 | 裸字母、Shift 加字母和所测保留组合被拒，空闲 F1–F12 可用 | 避免影响正常打字及系统操作 | 否 |
| C17 | 注入占用时可读到操作名，清空占用或换修饰键后可用 | 给出具体冲突来源 | 否，真实全局注册另测 |
| C18 | 两种语言的设置标题和冲突提示随选择更新，重读保留，跟随系统后清除覆盖 | 无需重启即可切换，重开保留 | 否 |
| C19 | 中英文地区变体匹配正确，不支持的第一首选和空列表按项目规则显示英文 | 回退结果稳定 | 否 |
| C20 | 不存在的语言代码回到跟随系统，选择器可用 English 和简体中文找回 | 始终能认出自己的语言 | 否 |
| C21 | 两种语言都能显示 0.85 秒、占用操作名和实际热键，无残余占位符 | 参数应随当前设置正确变化 | 否，提示适用条件另见 C26 |
| C22 | 四种开关分别关闭及再打开后，快照与重读值均正确 | 修改完成后保留开关状态 | 否，订阅回调时序另见 E25 |
| C23 | 四种录制收到 Esc 均退出，原值保留，各触发一次恢复回调 | 放弃录制不覆盖配置 | 否 |
| C24 | 录制取消键时按 Esc，原值退格（51）被改成 Esc（53），与页脚承诺不同 | Esc 放弃本次更改，另给“恢复 Esc”入口。若保留现有按法，应明确例外及放弃方式 | **是** |
| C25 | ⌃⇧ 被正确录入，之后冲突的 ⌥ 被拒，原值保留 | 失败不破坏可用组合 | 否 |
| C26 | 视图只看保存的键值，已禁用或注册失败时仍推荐按该键 | 只有实际可用才提示按键，否则推荐重新打开应用或聚焦搜索 | **是**，见 V04、V05 |
| C27 | 允许把两种回车设成取消键，处理代码先匹配取消，再匹配直接滚动模式的确认 | 进入直接滚动模式和录制两处都应识别冲突，明确该键的实际作用 | **是**，见 E21 |

### 重点复现依据

- **方向**。在空偏好中只打开“桌面切换 → 鼠标上下滚动反转”，不碰应用方向。重读后应用同轴也会打开。[Models.swift 第 392–405 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitchCore/Models.swift#L392) 每次读取都用桌面当前值填补未单独写入的应用方向。建议初次初始化或旧版迁移时保存独立值。
- **异常数值**。[Models.swift 第 129–142 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitchCore/Models.swift#L129) 仅做上下界限制。[SettingsWindowView.swift 第 421、454 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitch/SettingsWindowView.swift#L421) 会取整显示。正常滑块操作未发现产生 NaN 的路径。
- **跳过键**。[Shortcuts.swift 第 269、297、329、335 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitchCore/Shortcuts.swift#L269) 只按相等判断。[EventTapService.swift 第 935–951 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitchCore/EventTapService.swift#L935) 对跳过键按包含判断，[ScrollGestureRecognizer.swift 第 187–201 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitchCore/ScrollGestureRecognizer.swift#L187) 先执行跳过。C13 统计的是有序键对，每对含桌面与应用两种目标、两种录入顺序。50 对都存在跳过键是触发键真子集的情况，不能理解成 50 位用户或 50 次真实键盘操作。
- **重新启用**。[SettingsWindowView.swift 第 277、346 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitch/SettingsWindowView.swift#L277) 直接绑定开关。[ShortcutRecorderComponents.swift 第 183–208 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitch/ShortcutRecorderComponents.swift#L183) 能汇总冲突，但无法阻止该状态被保存。[ScrollGestureRecognizer.swift 第 196–216 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitchCore/ScrollGestureRecognizer.swift#L196) 在两个触发条件同时满足时先处理应用。
- **取消键**。[中文页脚第 103 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitchCore/Resources/zh-Hans.lproj/Localizable.strings#L103) 统一写着“录制期间按 Esc 取消”。[ShortcutRecorderComponents.swift 第 251–317 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitch/ShortcutRecorderComponents.swift#L251) 在录制取消键时直接保存键码。[Shortcuts.swift 第 345–362 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitchCore/Shortcuts.swift#L345) 不限制回车，[EventTapService.swift 第 819–846 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitchCore/EventTapService.swift#L819) 的取消分支优先。
- **找回设置**。[SettingsWindowView.swift 第 832–839 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitch/SettingsWindowView.swift#L832) 根据是否保存了热键选择提示。[AppDelegate.swift 第 371–390 行](https://github.com/Gotit-zhx/top-switch/blob/ebdcae2c0dd358150ae0dc50bb29f2e93887d676/Sources/TopSwitch/AppDelegate.swift#L371) 另行处理开关和注册失败。
