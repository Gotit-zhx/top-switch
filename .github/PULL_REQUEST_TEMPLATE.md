## Summary / 变更说明
<!-- Briefly describe what this PR fixes, improves, or documents. / 简要说明本次改动解决的问题、优化的体验或补充的文档。 -->


## Related Issue / 关联 Issue
<!-- Keep and fill in the issue number if applicable; remove otherwise. / 如有对应 Issue 请填写编号，无则删除。 -->
Closes #

## How Was This Tested? / 验证方式
<!-- Note your Mac/macOS version, input device (mouse/trackpad), commands run, and any live behaviors needing real-device verification. / 说明测试机器、macOS 版本、鼠标或触控板设备、运行过的命令，以及需实机复核的部分。 -->
- 

## Checklist / 提交前检查
- [ ] Ran `make lint-hot-path`, `make lint`, and `make test` with all checks passing (N/A for docs-only PRs) / 已通过 `make lint-hot-path`、`make lint` 与 `make test`（纯文档改动可忽略）
- [ ] Ran `make build` and verified signing cleanly (N/A for docs-only PRs) / 已通过 `make build` 与签名校验（纯文档改动可忽略）
- [ ] View state stays compatible with Command Line Tools (`@StateObject` / `@ObservedObject`, no Xcode-only macros) / 视图状态兼容独立命令行工具，未引入仅限 Xcode 的宏
- [ ] UI or copy changes update both `en.lproj` and `zh-Hans.lproj` and are checked in light/dark appearances / 界面或文案改动已同步中英文并检查浅深色外观
- [ ] User-visible behavior changes update `README.md`, `docs/zh-Hans/README.md`, `docs/GUIDE.md`, `docs/zh-Hans/GUIDE.md`, `site/content.json`, or `docs/CHANGELOG.md` as needed / 用户可见变动已同步对应中英文文档与更新日志
- [ ] Screenshots and notes contain no personal account names or sensitive data / 截图与说明中已移除个人隐私信息

## Screenshots (optional) / 界面截图（可选）
<!-- Before/after screenshots help review UI changes much faster. / 若涉及界面变动，附上前后对比截图会更便于审核。 -->
