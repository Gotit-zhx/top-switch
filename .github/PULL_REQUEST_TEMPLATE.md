## 这次改动做了什么 / Summary
<!-- 用一两段话说明这个 PR 解决了什么问题、改进了什么体验，或补充了哪些文档。 -->


## 关联 Issue / Related Issue
<!-- 如有对应 Issue，保留下行并填编号；没有可直接删掉。 -->
Closes #

## 验证方式 / How was this tested?
<!-- 说明你在哪台机器 / 哪个 macOS 版本 / 哪种输入设备（鼠标或触控板）上做过验证，以及还有哪些部分需要维护者实机复核。 -->
- 

## 提交前检查 / Checklist
- [ ] 已运行 `make test` 且单元测试全部通过（纯文档改动可忽略）
- [ ] 已运行 `make build` 且 `build/TopSwitch.app` 构建与签名检查通过（纯文档改动可忽略）
- [ ] 视图状态沿用 `@StateObject` / `@ObservedObject`，未引入仅限 Xcode 的宏（保持 Command Line Tools 环境可编译）
- [ ] 若涉及界面或文案变动：已同步更新 `en.lproj` 与 `zh-Hans.lproj`，并检查浅/深色外观
- [ ] 若涉及用户可见行为变动：已同步更新 `README.md`、`docs/README_ZH.md`、`docs/GUIDE.md`、`site/content.json` 或 `docs/CHANGELOG.md`（参见 `docs/GEO_SEO.md`）
- [ ] 提交的截图、测试说明中已移除个人账户名或敏感内容

## 界面对比截图（如涉及 UI 改动，可选） / Screenshots (optional)
<!-- 如果改动了设置窗口、菜单栏菜单或引导界面，附上改动前后的截图会方便审核很多。 -->
