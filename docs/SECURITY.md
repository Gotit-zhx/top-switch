# 安全与隐私说明 (Security Policy)

## 隐私承诺

**TopSwitch 是一款 100% 本地离线运行的开源 macOS 工具：**

- **零网络请求**：应用不包含任何联网代码、统计埋点、崩溃上报或远程服务器通信。
- **零输入记录**：尽管监听 `CGEventTap` 需要授予 macOS「辅助功能」权限，TopSwitch 仅读取滚动偏移量、修饰键（`⌥ Option`）与 `Esc` 取消键，绝不记录、存储或传输你的任何键盘文本输入或屏幕内容。
- **系统私有符号透明使用**：TopSwitch 仅通过 `dlopen`/`dlsym` 动态读取 `SkyLight.framework` 中的桌面切换符号热键配置（`CGSGetSymbolicHotKeyValue`）与当前显示器空间边界列表（`SLSCopyManagedDisplaySpaces`），不修改任何系统文件，完全兼容系统完整性保护（SIP）。

## 报告安全漏洞

如果你发现了任何潜在的安全隐患（如权限越界、虚拟修饰键未释放等），请通过 [GitHub Issues](https://github.com/Gotit-zhx/top-switch/issues) 或私信仓库维护者反馈，我们会在第一时间核实并修复。
