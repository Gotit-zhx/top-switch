# 安全与隐私说明

> 返回 [项目主页](../README.md) · [文档目录](README.md)

## 隐私承诺

**TopSwitch 完全在本地离线运行，所有代码公开可查：**

- **不联网**：不包含网络请求、数据统计、崩溃上报或远程更新检查。
- **不记录输入内容**：需要开启「辅助功能」权限，是为了判断鼠标滚轮/触控板滑动是否发生在顶部菜单栏，以及在按住 `⌥ Option` 切应用时响应取消键。正常打字、点击和屏幕内容不会被读取、保存或上传。
- **不修改系统文件**：所有设置仅保存在系统标准的本地用户偏好中，卸载时可一并清除。

---

## 技术说明（面向开发者与安全审计）

- **事件监听范围**（[`EventTapService.swift`](../Sources/TopSwitchCore/EventTapService.swift)）：
  - 常驻 `CGEventTap` 仅监听 `scrollWheel` 事件，不拦截键盘按键或鼠标点击；
  - 仅在用户主动触发菜单栏 `⌥ Option + 滚动` 应用切换会话期间，临时启用交互 Tap 监听 `flagsChanged`、`keyDown`（`Esc`）与点击确认，会话结束立即禁用；
  - 用户暂停 TopSwitch 时，所有 EventTap 与定时器全部停用。
- **私有框架符号调用**（[`SpaceSwitcher.swift`](../Sources/TopSwitchCore/SpaceSwitcher.swift)）：
  - 通过 `dlopen`/`dlsym` 只读调用 `SkyLight.framework` 的 `CGSGetSymbolicHotKeyValue`（读取用户当前桌面切换快捷键）与 `SLSCopyManagedDisplaySpaces`（获取当前显示器空间边界）；
  - 不注入其他进程，不修改系统文件，完全兼容 SIP。

---

## 安全问题反馈

如发现权限越界、修饰键状态残留或其他安全隐患，请通过 [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues) 提交，或直接联系维护者。
