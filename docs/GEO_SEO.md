# TopSwitch GEO & SEO 当前现状与维护索引

[中文主页](zh-Hans/README.md) · [English](../README.md) · [文档目录](README.md) · [官网](https://gotit-zhx.github.io/top-switch/) · [贡献与发版](CONTRIBUTING.md)

> **定位说明**：本文件记录 **TopSwitch** 自身的 GEO / SEO 落地现状、仓内需随功能演进维护的文件清单，以及指向同级 **macOS Plugins GEO/SEO 统一优化目录** 的索引。跨项目方法论、竞品策略、关键词簇与站外分发素材均独立存放在同级优化目录中，不与本仓源码混放。

---

## 1. 当前 GEO & SEO 状态快照

- **同步版本**：`v1.3.5`（最后核查：2026-12-27）
- **官方双语站（GitHub Pages · HTTPS · 12 页 HTML + 12 份 `.md` AI 镜像）**：
  - 英文主站：https://gotit-zhx.github.io/top-switch/ · [Compare](https://gotit-zhx.github.io/top-switch/compare/) · [FAQ](https://gotit-zhx.github.io/top-switch/faq/) · [Changelog](https://gotit-zhx.github.io/top-switch/changelog/)
  - 英文专题指南：[Linux Top-Bar Scroll on macOS](https://gotit-zhx.github.io/top-switch/guides/linux-top-bar-scroll-macos/) · [External Mouse, Mos & LinearMouse Guide](https://gotit-zhx.github.io/top-switch/guides/mos-linearmouse-spaces-scrolling/)
  - 简体中文：https://gotit-zhx.github.io/top-switch/zh/ · [竞品对比](https://gotit-zhx.github.io/top-switch/zh/compare/) · [常见问题](https://gotit-zhx.github.io/top-switch/zh/faq/) · [更新日志](https://gotit-zhx.github.io/top-switch/zh/changelog/)
  - 中文专题指南：[macOS 顶栏像 Linux 一样滚轮切桌面](https://gotit-zhx.github.io/top-switch/zh/guides/linux-top-bar-scroll-macos/) · [外接鼠标搭配 Mos / LinearMouse 调优](https://gotit-zhx.github.io/top-switch/zh/guides/mos-linearmouse-spaces-scrolling/)
- **机器可读协议（官网 + 仓库双端同步）**：
  - [`llms.txt`](../llms.txt) / [`llms-full.txt`](../llms-full.txt) + 全站 12 份零 HTML 噪声 `.md` 镜像（`<link rel="alternate" type="text/markdown">`）
  - [`feed.xml`](https://gotit-zhx.github.io/top-switch/feed.xml)（Atom 1.0 发版订阅源）· [`manifest.webmanifest`](https://gotit-zhx.github.io/top-switch/manifest.webmanifest)
  - [`sitemap.xml`](https://gotit-zhx.github.io/top-switch/sitemap.xml)（12 页完整双向 `hreflang`：`en` / `zh-Hans` / `x-default`）
  - [`robots.txt`](https://gotit-zhx.github.io/top-switch/robots.txt)（显式放行 Google/Bing/OAI/GPT/Perplexity/Claude/Apple 等检索与 AI 爬虫）
  - JSON-LD `@graph`：`SoftwareApplication`（含 `isRelatedTo` 互链 DockFlip）+ `TechArticle` + `CollectionPage` + `WebSite` + `WebPage` + `HowTo` + `FAQPage` + `BreadcrumbList`
- **GitHub 发现层**：
  - 根目录 [`README.md`](../README.md) 为英文主版，[`docs/zh-Hans/README.md`](zh-Hans/README.md) 为中文版，中英文用户文档分别位于 [`docs/`](README.md) 与 [`docs/zh-Hans/`](zh-Hans/README.md)
  - 仓库 Description（英文优先+中文补充）、Homepage（指向官网）、满额 20 个 Topics 均已同步
  - `1200×630` Social preview 已上传生效（[`docs/assets/og-en.png`](assets/og-en.png)）
  - [`CITATION.cff`](../CITATION.cff) 与 [`Casks/topswitch.rb`](../Casks/topswitch.rb) 均指向官网并保持版本一致
- **搜索引擎与 AI 收录（2026-12-25 核查）**：
  - **Google Search Console**：首页已编入索引（1 页已收录、0 报错），已出现 3 次自然展示（平均排名 6.0）；`sitemap.xml` / `feed.xml` 仍处于冷启动待抓取状态
  - **Bing Webmaster Tools**：`sitemap.xml`（`Success` · 12 URLs）与 `feed.xml`（`Success` · 10 URLs）零报错生效，展示数据待回传
  - **GEO 实测**：英文纯非品牌词 `scroll macOS menu bar switch spaces app` 已排第 1（引用官网 `gotit-zhx.github.io`）；本轮已补充中文「外接鼠标滚轮切换虚拟桌面」高意图问答与文档关键词
- **站外待办（Earned Media）**：Awesome-Mac PR、AlternativeTo、Product Hunt、Reddit/V2EX/Show HN 跟踪台账维护在同级优化目录。

---

## 2. 仓内 GEO / SEO 资产映射与更新触发条件

当 TopSwitch **发布新版本**或**新增用户可见功能**时，按此表核对仓内资产：

| 仓内路径 | 职责 | 何时更新 |
| --- | --- | --- |
| [`site/content.json`](../site/content.json) | 官网中英双语 SSOT 内容源（Answer-First 摘要、实测参数、对比表、FAQ） | 新增核心特性、灵敏度默认值变化或竞品格局变化时 |
| [`scripts/build_site.py`](../scripts/build_site.py) | 零依赖静态站生成器（自动读取 `Info.plist`、`Casks/topswitch.rb`、`CHANGELOG.md`） | 仅改站点结构/Schema 时；每次发版运行 `--sync-root --check` |
| [`llms.txt`](../llms.txt) · [`llms-full.txt`](../llms-full.txt) | 仓库根目录 AI 索引与全量参考文档 | 运行 `python3 scripts/build_site.py --out _site --sync-root --check` 自动同步 |
| [`README.md`](../README.md) · [`docs/zh-Hans/README.md`](zh-Hans/README.md) | GitHub 英文主版与中文版主页 | 新增可见功能、安装方式或对比维度变更时 |
| [`docs/FAQ.md`](FAQ.md) · [`docs/zh-Hans/FAQ.md`](zh-Hans/FAQ.md) | 独立中英文 FAQ | 新增高频排查、平滑滚动工具兼容或 AI 易误解问题时 |
| [`CITATION.cff`](../CITATION.cff) | GitHub 引用元数据 | 每次发版同步 `version` 与 `date-released` |
| [`Casks/topswitch.rb`](../Casks/topswitch.rb) | Homebrew Cask 描述、官网与版本校验 | `release.yml` 自动更新版本与 SHA-256 |
| [`docs/assets/og-en.png`](assets/og-en.png) · [`og-zh.png`](assets/og-zh.png) | `1200×630` OpenGraph 与 GitHub Social preview | 核心卖点或界面大改版时更新并重传 GitHub Settings |
| [`.github/workflows/pages.yml`](../.github/workflows/pages.yml) | 自动构建、校验并部署 GitHub Pages | 推送 `main` 改动上述路径或发布 Release 自动触发 |

### 单仓快速校验与同步命令

```bash
python3 scripts/build_site.py --out _site --sync-root --check
```

---

## 3. 同级产品线总控与 GEO/SEO 中枢索引（Local Workspace Hub）

与本仓库同级的跨项目总控与优化中枢位于本地工作区 `../macos-plugins-hub/`（可在多根工作区 `../macos-plugins.code-workspace` 中与 `dock-flip`、`top-switch` 一同打开）：

| 目标内容 | 本地相对路径（相对于 `top-switch/` 根目录） |
| --- | --- |
| 总控索引与多项目注册表（SSOT） | `../macos-plugins-hub/README.md` · `../macos-plugins-hub/projects.json` |
| 一键工作区拉取与状态脚本 | `../macos-plugins-hub/scripts/bootstrap.sh` |
| **TopSwitch 深度 GEO/SEO 策略档案**（关键词簇、实测事实库、站外文案） | `../macos-plugins-hub/geo-seo/projects/top-switch.md` |
| 全局现状看板、站外分发台账与 AI 引用监测 Prompt | `../macos-plugins-hub/geo-seo/STATUS.md` |
| 发版与功能升级维护手册（SOP） | `../macos-plugins-hub/geo-seo/MAINTENANCE.md` |
| GEO & SEO 头部方法论参考 | `../macos-plugins-hub/geo-seo/METHODOLOGY.md` |
| 一键跨项目漂移巡检与同步脚本 | `python3 ../macos-plugins-hub/scripts/audit_all.py --project top-switch --sync --live` |
| 姊妹项目 DockFlip 仓库与索引 | `../dock-flip/docs/GEO_SEO.md` |
