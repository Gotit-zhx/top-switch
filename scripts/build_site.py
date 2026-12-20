#!/usr/bin/env python3
"""SSOT static website, JSON-LD, sitemap.xml, Atom feed, .md mirrors, and llms.txt generator.

Reads live release metadata from Resources/Info.plist, Casks/*.rb, and docs/CHANGELOG.md,
combines it with site/content.json, generates a zero-dependency bilingual (EN + ZH-Hans)
static site optimized for SEO & GEO (12 HTML pages, 12 clean .md mirrors, Atom feed.xml,
manifest.webmanifest, sitemap.xml, robots.txt, llms.txt, llms-full.txt), and optionally
syncs repo-root llms.txt / llms-full.txt.
"""

from __future__ import annotations

import argparse
import html
import json
import plistlib
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
from html.parser import HTMLParser
from pathlib import Path
from typing import Any

STYLE_CSS = """\
:root {
  --bg: #f6f9fe;
  --bg-elevated: rgba(255, 255, 255, 0.86);
  --bg-card: #ffffff;
  --bg-subtle: #edf4fc;
  --bg-code: #0f172a;
  --text: #0f172a;
  --text-muted: #475569;
  --text-soft: #64748b;
  --border: rgba(15, 23, 42, 0.10);
  --border-strong: rgba(15, 23, 42, 0.16);
  --accent: #0284c7;
  --accent-hover: #0369a1;
  --accent-soft: rgba(2, 132, 199, 0.10);
  --accent-border: rgba(2, 132, 199, 0.28);
  --ok: #15803d;
  --ok-soft: rgba(21, 128, 61, 0.10);
  --shadow-sm: 0 2px 10px rgba(15, 23, 42, 0.05);
  --shadow-md: 0 12px 34px rgba(15, 23, 42, 0.08);
  --radius-sm: 10px;
  --radius-md: 16px;
  --radius-lg: 22px;
  --max-w: 1080px;
  --font-sans: -apple-system, BlinkMacSystemFont, "SF Pro Text", "SF Pro Display", "PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", system-ui, sans-serif;
  --font-mono: ui-monospace, "SF Mono", SFMono-Regular, Menlo, Monaco, Consolas, monospace;
}

@media (prefers-color-scheme: dark) {
  :root {
    --bg: #0b1120;
    --bg-elevated: rgba(15, 23, 42, 0.82);
    --bg-card: #111b2e;
    --bg-subtle: #162238;
    --bg-code: #070c18;
    --text: #f1f5f9;
    --text-muted: #cbd5e1;
    --text-soft: #94a3b8;
    --border: rgba(148, 163, 184, 0.16);
    --border-strong: rgba(148, 163, 184, 0.28);
    --accent: #38bdf8;
    --accent-hover: #7dd3fc;
    --accent-soft: rgba(56, 189, 248, 0.14);
    --accent-border: rgba(56, 189, 248, 0.34);
    --ok: #4ade80;
    --ok-soft: rgba(74, 222, 128, 0.14);
    --shadow-sm: 0 2px 12px rgba(0, 0, 0, 0.30);
    --shadow-md: 0 16px 40px rgba(0, 0, 0, 0.45);
  }
}

*, *::before, *::after { box-sizing: border-box; }
html { scroll-behavior: smooth; -webkit-text-size-adjust: 100%; }

body {
  margin: 0;
  font-family: var(--font-sans);
  font-size: 16px;
  line-height: 1.65;
  color: var(--text);
  background:
    radial-gradient(960px 520px at 88% -8%, var(--accent-soft), transparent 62%),
    radial-gradient(760px 460px at 8% 12%, var(--accent-soft), transparent 68%),
    var(--bg);
  min-height: 100vh;
}

img, svg { max-width: 100%; height: auto; display: block; }
a { color: var(--accent); text-decoration: none; }
a:hover { color: var(--accent-hover); text-decoration: underline; }
a:focus-visible, button:focus-visible {
  outline: 2px solid var(--accent);
  outline-offset: 2px;
  border-radius: 6px;
}

.skip-link {
  position: absolute;
  left: -9999px;
  top: 8px;
  background: var(--accent);
  color: #fff;
  padding: 8px 14px;
  border-radius: 8px;
  font-weight: 600;
  z-index: 999;
}
.skip-link:focus { left: 12px; }

.container {
  width: 100%;
  max-width: var(--max-w);
  margin: 0 auto;
  padding: 0 24px;
}

.site-header {
  position: sticky;
  top: 0;
  z-index: 50;
  background: var(--bg-elevated);
  backdrop-filter: saturate(180%) blur(18px);
  -webkit-backdrop-filter: saturate(180%) blur(18px);
  border-bottom: 1px solid var(--border);
}

.header-inner {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
  min-height: 64px;
  flex-wrap: wrap;
  padding: 8px 0;
}

.brand {
  display: inline-flex;
  align-items: center;
  gap: 10px;
  font-weight: 700;
  font-size: 1.08rem;
  color: var(--text);
  letter-spacing: -0.02em;
}
.brand:hover { text-decoration: none; color: var(--text); }
.brand img { width: 30px; height: 30px; border-radius: 7px; }

.site-nav {
  display: flex;
  align-items: center;
  gap: 5px;
  flex-wrap: wrap;
}

.site-nav a {
  padding: 6px 11px;
  border-radius: 8px;
  font-size: 0.91rem;
  font-weight: 500;
  color: var(--text-muted);
  transition: background-color 0.15s ease, color 0.15s ease;
}
.site-nav a:hover,
.site-nav a[aria-current="page"] {
  background: var(--accent-soft);
  color: var(--text);
  text-decoration: none;
}

.lang-switch {
  border: 1px solid var(--border-strong);
  color: var(--text) !important;
  font-weight: 600 !important;
}

.hero { padding: 52px 0 34px; }
.hero-head {
  display: flex;
  align-items: center;
  gap: 14px;
  flex-wrap: wrap;
  margin-bottom: 18px;
}
.hero-icon { width: 68px; height: 68px; border-radius: 16px; box-shadow: var(--shadow-md); }
.badge-row { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; }

.pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 4px 12px;
  border-radius: 999px;
  font-size: 0.82rem;
  font-weight: 600;
  background: var(--accent-soft);
  color: var(--accent);
  border: 1px solid var(--accent-border);
}
.pill-ok { background: var(--ok-soft); color: var(--ok); border-color: transparent; }

.meta-row {
  display: flex;
  flex-wrap: wrap;
  gap: 8px 16px;
  font-size: 0.88rem;
  color: var(--text-soft);
  margin: 0 0 18px;
}

h1 {
  margin: 0 0 16px;
  font-size: clamp(1.95rem, 4.2vw, 3.0rem);
  line-height: 1.16;
  letter-spacing: -0.03em;
  font-weight: 800;
}
h2 {
  margin: 0 0 12px;
  font-size: clamp(1.38rem, 2.5vw, 1.85rem);
  line-height: 1.24;
  letter-spacing: -0.02em;
  font-weight: 750;
}
h3 { margin: 0 0 8px; font-size: 1.12rem; line-height: 1.35; font-weight: 700; }

.answer-box {
  margin: 0 0 26px;
  padding: 18px 22px;
  background: var(--bg-card);
  border: 1px solid var(--border);
  border-left: 4px solid var(--accent);
  border-radius: var(--radius-md);
  box-shadow: var(--shadow-sm);
  font-size: 1.04rem;
  color: var(--text);
}
.answer-box p { margin: 0; }
.answer-box p + p { margin-top: 8px; color: var(--text-muted); font-size: 0.96rem; }

.cta-row { display: flex; flex-wrap: wrap; gap: 12px; margin-bottom: 28px; }

.btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  padding: 11px 20px;
  border-radius: 11px;
  font-size: 0.96rem;
  font-weight: 650;
  border: 1px solid transparent;
  cursor: pointer;
  transition: transform 0.12s ease, background-color 0.15s ease, border-color 0.15s ease;
}
.btn:hover { text-decoration: none; transform: translateY(-1px); }
.btn-primary {
  background: var(--accent);
  color: #ffffff;
  box-shadow: 0 6px 18px rgba(2, 132, 199, 0.28);
}
.btn-primary:hover { background: var(--accent-hover); color: #ffffff; }
.btn-secondary { background: var(--bg-card); color: var(--text); border-color: var(--border-strong); }
.btn-secondary:hover { background: var(--bg-subtle); color: var(--text); }

.facts-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(152px, 1fr));
  gap: 12px;
  margin: 0;
}
.fact-item {
  background: var(--bg-card);
  border: 1px solid var(--border);
  border-radius: var(--radius-sm);
  padding: 13px 15px;
  box-shadow: var(--shadow-sm);
}
.fact-item dt {
  font-size: 0.78rem;
  font-weight: 600;
  color: var(--text-soft);
  text-transform: uppercase;
  letter-spacing: 0.03em;
  margin-bottom: 3px;
}
.fact-item dd { margin: 0; font-size: 0.96rem; font-weight: 700; color: var(--text); }

.section { padding: 34px 0; }
.section-lead { margin: 0 0 22px; color: var(--text-muted); max-width: 74ch; font-size: 1.02rem; }

.demo-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(280px, 1fr)); gap: 18px; }
.feature-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(290px, 1fr)); gap: 16px; }
.guide-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(310px, 1fr)); gap: 18px; }

.card {
  background: var(--bg-card);
  border: 1px solid var(--border);
  border-radius: var(--radius-md);
  padding: 20px;
  box-shadow: var(--shadow-sm);
}
.demo-card img {
  width: 100%;
  border-radius: 12px;
  margin-bottom: 14px;
  border: 1px solid var(--border);
  background: var(--bg-subtle);
}
.card p { margin: 0; color: var(--text-muted); font-size: 0.95rem; }
.card p + p { margin-top: 10px; }

.showcase {
  margin: 0;
  background: var(--bg-card);
  border: 1px solid var(--border);
  border-radius: var(--radius-lg);
  padding: 22px;
  box-shadow: var(--shadow-md);
  text-align: center;
}
.showcase img { margin: 0 auto; border-radius: 12px; }
.showcase figcaption { margin-top: 12px; font-size: 0.9rem; color: var(--text-soft); }

.table-wrap {
  overflow-x: auto;
  background: var(--bg-card);
  border: 1px solid var(--border);
  border-radius: var(--radius-md);
  box-shadow: var(--shadow-sm);
}
table { width: 100%; border-collapse: collapse; font-size: 0.93rem; }
th, td {
  padding: 13px 15px;
  text-align: left;
  border-bottom: 1px solid var(--border);
  vertical-align: top;
}
thead th { background: var(--bg-subtle); font-weight: 700; color: var(--text); white-space: nowrap; }
tbody tr:last-child td { border-bottom: 0; }
tbody tr.highlight-row { background: var(--accent-soft); }
tbody tr.highlight-row td:first-child { font-weight: 750; color: var(--text); }

.install-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(310px, 1fr)); gap: 18px; }

.code-block {
  position: relative;
  background: var(--bg-code);
  color: #e2e8f0;
  border-radius: 12px;
  padding: 15px 16px;
  overflow-x: auto;
  font-family: var(--font-mono);
  font-size: 0.86rem;
  line-height: 1.55;
  margin: 12px 0;
}
.code-block pre { margin: 0; white-space: pre; }
.copy-btn {
  position: absolute;
  top: 10px;
  right: 10px;
  padding: 5px 10px;
  border-radius: 7px;
  border: 1px solid rgba(148, 163, 184, 0.35);
  background: rgba(30, 41, 59, 0.9);
  color: #f8fafc;
  font-size: 0.78rem;
  font-weight: 600;
  cursor: pointer;
}
.copy-btn:hover { background: rgba(51, 65, 85, 0.95); }

code {
  font-family: var(--font-mono);
  font-size: 0.88em;
  background: var(--bg-subtle);
  padding: 2px 6px;
  border-radius: 5px;
}
.code-block code { background: none; padding: 0; }

.steps-list { margin: 14px 0 0; padding-left: 20px; }
.steps-list li { margin-bottom: 10px; color: var(--text-muted); }
.steps-list strong { color: var(--text); }

.sha-line {
  font-family: var(--font-mono);
  font-size: 0.78rem;
  color: var(--text-soft);
  word-break: break-all;
  margin-top: 10px;
}

.callout {
  background: var(--bg-card);
  border: 1px solid var(--border);
  border-radius: var(--radius-md);
  padding: 22px 24px;
  box-shadow: var(--shadow-sm);
}

.check-list {
  list-style: none;
  padding: 0;
  margin: 14px 0 0;
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(260px, 1fr));
  gap: 10px 18px;
}
.check-list li { padding-left: 24px; position: relative; color: var(--text-muted); font-size: 0.95rem; }
.check-list li::before { content: "✓"; position: absolute; left: 0; color: var(--ok); font-weight: 800; }

.faq-list, .release-list { display: grid; gap: 14px; }

.faq-item, .release-item {
  background: var(--bg-card);
  border: 1px solid var(--border);
  border-radius: var(--radius-md);
  padding: 20px 22px;
  box-shadow: var(--shadow-sm);
}
.faq-item h3, .faq-item h2 { margin-bottom: 8px; }
.faq-item p, .release-item p { margin: 0; color: var(--text-muted); font-size: 0.96rem; }
.faq-item p + p, .release-item p + p { margin-top: 8px; }

.release-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 10px;
  margin-bottom: 10px;
}
.release-item ul { margin: 8px 0 0; padding-left: 20px; color: var(--text-muted); font-size: 0.95rem; }
.release-item li { margin-bottom: 6px; }

.companion-card {
  background: var(--bg-card);
  border: 1px solid var(--border);
  border-radius: var(--radius-lg);
  padding: 24px;
  box-shadow: var(--shadow-md);
}
.companion-card img { margin: 16px auto 0; border-radius: 12px; border: 1px solid var(--border); }

.breadcrumb {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  font-size: 0.88rem;
  color: var(--text-soft);
  margin-bottom: 14px;
}

.site-footer {
  margin-top: 32px;
  border-top: 1px solid var(--border);
  padding: 28px 0 42px;
  font-size: 0.88rem;
  color: var(--text-soft);
}
.footer-grid { display: flex; flex-wrap: wrap; justify-content: space-between; gap: 16px 28px; align-items: center; }
.footer-links { display: flex; flex-wrap: wrap; gap: 10px 18px; }

@media (max-width: 640px) {
  .container { padding: 0 16px; }
  .hero { padding: 34px 0 24px; }
  .section { padding: 26px 0; }
  .header-inner { min-height: 56px; }
}
"""

COPY_JS = """\
<script>
document.addEventListener('click', function (e) {
  var btn = e.target.closest('[data-copy]');
  if (!btn) return;
  var text = btn.getAttribute('data-copy');
  if (!navigator.clipboard) return;
  navigator.clipboard.writeText(text).then(function () {
    var old = btn.textContent;
    btn.textContent = btn.getAttribute('data-copied') || 'Copied';
    setTimeout(function () { btn.textContent = old; }, 1600);
  });
});
</script>"""


def esc(value: str) -> str:
    return html.escape(str(value), quote=True)


def render_inline(text: str) -> str:
    """Escape HTML and convert lightweight inline links, `code`, and **bold** markers."""
    escaped = esc(text)
    escaped = re.sub(r"\[([^\]]+)\]\((https?://[^)]+)\)", r'<a href="\2">\1</a>', escaped)
    escaped = re.sub(r"`([^`]+)`", r"<code>\1</code>", escaped)
    escaped = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", escaped)
    return escaped


def strip_md(text: str) -> str:
    cleaned = re.sub(r"\[([^\]]+)\]\((https?://[^)]+)\)", r"\1", text)
    return re.sub(r"[`*]", "", cleaned)


def git_tag_date(root: Path, tag: str) -> str:
    for ref in (tag, f"v{tag.lstrip('v')}"):
        try:
            out = subprocess.check_output(
                ["git", "-C", str(root), "log", "-1", "--format=%cs", ref],
                text=True,
                stderr=subprocess.DEVNULL,
            ).strip()
            if out:
                return out
        except Exception:
            continue
    return ""


def parse_changelog(root: Path, max_items: int = 10) -> list[dict[str, Any]]:
    """Parse docs/CHANGELOG.md (supports both `## v1.3.4` and `## [1.3.3] - 2026-12-19`)."""
    ch_path = root / "docs" / "CHANGELOG.md"
    if not ch_path.exists():
        return []

    text = ch_path.read_text(encoding="utf-8")
    sections = re.split(r"(?m)^##\s+", text)
    releases: list[dict[str, Any]] = []

    for sec in sections[1:]:
        lines = sec.splitlines()
        if not lines:
            continue
        header = lines[0].strip()
        m = re.match(r"^\[?v?(\d+\.\d+\.\d+)\]?(?:\s*-\s*(\d{4}-\d{2}-\d{2}))?", header)
        if not m:
            continue
        ver = m.group(1)
        tag = f"v{ver}"
        date = m.group(2) or git_tag_date(root, tag) or "2026-12-19"

        body_lines = [ln.rstrip() for ln in lines[1:]]
        zh_items: list[str] = []
        en_items: list[str] = []

        for ln in body_lines:
            s = ln.strip()
            if not s or s.startswith("支持 macOS 13") or s.startswith("<!--"):
                continue
            # Strip bullet prefix for classification
            is_bullet = s.startswith("- ")
            content = s[2:].strip() if is_bullet else s
            # Remove relative markdown links to internal qa/ files so public site never 404s
            content = re.sub(r"\[([^\]]+)\]\((?!https?://)[^)]+\)", r"\1", content)
            has_cjk = bool(re.search(r"[\u4e00-\u9fff]", content))
            if has_cjk:
                zh_items.append(content)
            else:
                en_items.append(content)

        if not en_items and zh_items:
            en_items = zh_items[:]
        if not zh_items and en_items:
            zh_items = en_items[:]

        releases.append({
            "version": ver,
            "tag": tag,
            "date": date,
            "en": en_items,
            "zh": zh_items,
        })
        if len(releases) >= max_items:
            break

    return releases


def load_live_meta(root: Path, cfg: dict[str, Any]) -> dict[str, str]:
    plist_path = root / "Resources" / "Info.plist"
    with plist_path.open("rb") as f:
        plist = plistlib.load(f)

    version = str(plist["CFBundleShortVersionString"])
    bundle_id = str(plist["CFBundleIdentifier"])
    min_macos = str(plist.get("LSMinimumSystemVersion", "13.0"))

    cask_path = root / "Casks" / f"{cfg['cask_name']}.rb"
    cask_text = cask_path.read_text(encoding="utf-8")
    m_sha = re.search(r'^\s*sha256\s+"([0-9a-fA-F]{64})"', cask_text, re.MULTILINE)
    sha256 = m_sha.group(1) if m_sha else ""
    m_url = re.search(r'^\s*url\s+"([^"]+)"', cask_text, re.MULTILINE)
    dmg_url = m_url.group(1).replace("#{version}", version) if m_url else (
        f"https://github.com/{cfg['owner']}/{cfg['repo']}/releases/download/v{version}/{cfg['app_name']}-{version}.dmg"
    )

    date_modified = cfg.get("date_modified", "")
    changelog_path = root / "docs" / "CHANGELOG.md"
    if changelog_path.exists():
        ch_text = changelog_path.read_text(encoding="utf-8")
        m_date = re.search(r"^##\s+\[?" + re.escape(version) + r"\]?\s*-\s*(\d{4}-\d{2}-\d{2})", ch_text, re.MULTILINE)
        if m_date:
            date_modified = m_date.group(1)
    if not date_modified:
        date_modified = git_tag_date(root, f"v{version}")
    if not date_modified:
        try:
            date_modified = subprocess.check_output(
                ["git", "-C", str(root), "log", "-1", "--format=%cs"],
                text=True,
                stderr=subprocess.DEVNULL,
            ).strip()
        except Exception:
            date_modified = "2026-12-20"

    return {
        "version": version,
        "tag": f"v{version}",
        "bundle_id": bundle_id,
        "min_macos": min_macos,
        "sha256": sha256,
        "dmg_url": dmg_url,
        "dmg_name": f"{cfg['app_name']}-{version}.dmg",
        "date_modified": date_modified,
    }


def interpolate(obj: Any, values: dict[str, str]) -> Any:
    if isinstance(obj, str):
        for k, v in values.items():
            obj = obj.replace("{" + k + "}", v)
        return obj
    if isinstance(obj, list):
        return [interpolate(x, values) for x in obj]
    if isinstance(obj, dict):
        return {k: interpolate(v, values) for k, v in obj.items()}
    return obj


def page_url(base_url: str, rel_path: str) -> str:
    base = base_url.rstrip("/")
    if not rel_path or rel_path == "/":
        return f"{base}/"
    return f"{base}/{rel_path.strip('/')}/"


def asset_prefix(rel_path: str) -> str:
    depth = len([p for p in rel_path.strip("/").split("/") if p])
    return "../" * depth


def build_software_schema(cfg: dict[str, Any], meta: dict[str, str], lang: str) -> dict[str, Any]:
    loc = cfg["locales"][lang]
    base_url = cfg["site_url"].rstrip("/")
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"
    companion = cfg["companion"]

    return {
        "@type": "SoftwareApplication",
        "@id": f"{base_url}/#software",
        "name": cfg["app_name"],
        "alternateName": cfg["alternate_names"],
        "description": strip_md(loc["answer_lead"]),
        "url": page_url(base_url, "" if lang == "en" else "zh"),
        "applicationCategory": "UtilitiesApplication",
        "applicationSubCategory": cfg["sub_category"],
        "operatingSystem": f"macOS {meta['min_macos']} or later (Ventura, Sonoma, Sequoia, Tahoe)",
        "processorRequirements": "Apple Silicon (arm64) or Intel (x86_64) Universal Binary",
        "softwareRequirements": f"macOS {meta['min_macos']}+ and macOS Accessibility permission",
        "softwareVersion": meta["version"],
        "fileSize": cfg["dmg_size"],
        "downloadUrl": meta["dmg_url"],
        "installUrl": f"{repo_url}/releases/latest",
        "releaseNotes": f"{base_url}/{'zh/' if lang == 'zh' else ''}changelog/",
        "codeRepository": repo_url,
        "programmingLanguage": "Swift",
        "license": "https://opensource.org/licenses/MIT",
        "isAccessibleForFree": True,
        "inLanguage": ["en", "zh-Hans"],
        "datePublished": cfg["date_published"],
        "dateModified": meta["date_modified"],
        "image": f"{base_url}/assets/{loc['og_image']}",
        "screenshot": [f"{base_url}/assets/{s}" for s in loc["schema_screenshots"]],
        "featureList": [strip_md(x) for x in loc["schema_features"]],
        "offers": {
            "@type": "Offer",
            "price": "0",
            "priceCurrency": "USD",
            "availability": "https://schema.org/InStock",
        },
        "author": {
            "@type": "Person",
            "@id": f"https://github.com/{cfg['owner']}#person",
            "name": cfg["owner"],
            "url": f"https://github.com/{cfg['owner']}",
        },
        "sameAs": [
            repo_url,
            f"{repo_url}/releases/latest",
        ],
        "isRelatedTo": {
            "@type": "SoftwareApplication",
            "name": companion["name"],
            "url": companion["site_url"],
            "codeRepository": companion["repo_url"],
            "operatingSystem": "macOS 13.0 or later",
            "applicationCategory": "UtilitiesApplication",
        },
    }


def build_faq_schema(faq_items: list[dict[str, Any]]) -> dict[str, Any]:
    return {
        "@type": "FAQPage",
        "mainEntity": [
            {
                "@type": "Question",
                "name": strip_md(item["q"]),
                "acceptedAnswer": {
                    "@type": "Answer",
                    "text": " ".join(strip_md(p) for p in item["a"]),
                },
            }
            for item in faq_items
        ],
    }


def build_howto_schema(
    title: str,
    desc: str,
    steps: list[dict[str, str]],
    step_url: str,
    min_macos: str,
) -> dict[str, Any]:
    return {
        "@type": "HowTo",
        "name": strip_md(title),
        "description": strip_md(desc),
        "totalTime": "PT2M",
        "tool": [
            {"@type": "HowToTool", "name": f"Mac running macOS {min_macos} or later"},
        ],
        "step": [
            {
                "@type": "HowToStep",
                "position": idx + 1,
                "name": strip_md(step["title"]),
                "text": strip_md(step["body"]),
                "url": step_url,
            }
            for idx, step in enumerate(steps)
        ],
    }


def build_breadcrumb_schema(items: list[tuple[str, str]]) -> dict[str, Any]:
    return {
        "@type": "BreadcrumbList",
        "itemListElement": [
            {
                "@type": "ListItem",
                "position": idx + 1,
                "name": name,
                "item": url,
            }
            for idx, (name, url) in enumerate(items)
        ],
    }


def render_head(
    *,
    cfg: dict[str, Any],
    meta: dict[str, str],
    lang: str,
    rel_path: str,
    en_rel: str,
    zh_rel: str,
    title: str,
    description: str,
    json_ld_graph: list[dict[str, Any]],
    og_type: str = "website",
    robots_content: str = "index, follow, max-image-preview:large, max-snippet:-1, max-video-preview:-1",
) -> str:
    base_url = cfg["site_url"].rstrip("/")
    canonical = page_url(base_url, rel_path)
    md_url = f"{canonical}index.md"
    en_url = page_url(base_url, en_rel)
    zh_url = page_url(base_url, zh_rel)
    loc = cfg["locales"][lang]
    prefix = asset_prefix(rel_path)
    og_img = f"{base_url}/assets/{loc['og_image']}"
    og_locale = "en_US" if lang == "en" else "zh_CN"
    og_alt_locale = "zh_CN" if lang == "en" else "en_US"
    companion_url = cfg["companion"]["site_url"].rstrip("/") + ("/zh/" if lang == "zh" else "/")
    ld_json = json.dumps(
        {"@context": "https://schema.org", "@graph": json_ld_graph},
        ensure_ascii=False,
        indent=2,
    ).replace("</", "<\\/")

    ver = cfg.get("verification", {})
    ver_lines: list[str] = []
    if ver.get("google"):
        ver_lines.append(f'  <meta name="google-site-verification" content="{esc(ver["google"])}">')
    if ver.get("bing"):
        ver_lines.append(f'  <meta name="msvalidate.01" content="{esc(ver["bing"])}">')
    ver_block = ("\n" + "\n".join(ver_lines)) if ver_lines else ""

    return f"""\
<!doctype html>
<html lang="{esc(loc['lang'])}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{esc(title)}</title>
  <meta name="description" content="{esc(description)}">
  <meta name="robots" content="{esc(robots_content)}">
  <meta name="author" content="{esc(cfg['owner'])}">{ver_block}
  <meta name="theme-color" content="#f6f9fe" media="(prefers-color-scheme: light)">
  <meta name="theme-color" content="#0b1120" media="(prefers-color-scheme: dark)">
  <link rel="canonical" href="{esc(canonical)}">
  <link rel="alternate" hreflang="en" href="{esc(en_url)}">
  <link rel="alternate" hreflang="zh-Hans" href="{esc(zh_url)}">
  <link rel="alternate" hreflang="x-default" href="{esc(en_url)}">
  <link rel="alternate" type="text/markdown" title="{esc(title)} (Markdown)" href="{esc(md_url)}">
  <link rel="alternate" type="text/plain" title="LLMs.txt" href="{esc(base_url)}/llms.txt">
  <link rel="alternate" type="application/atom+xml" title="{esc(cfg['app_name'])} Releases" href="{esc(base_url)}/feed.xml">
  <link rel="manifest" href="{prefix}manifest.webmanifest">
  <link rel="icon" type="image/png" href="{prefix}assets/app-icon.png">
  <link rel="apple-touch-icon" href="{prefix}assets/app-icon.png">
  <meta property="og:type" content="{esc(og_type)}">
  <meta property="og:site_name" content="{esc(cfg['app_name'])}">
  <meta property="og:title" content="{esc(title)}">
  <meta property="og:description" content="{esc(description)}">
  <meta property="og:url" content="{esc(canonical)}">
  <meta property="og:image" content="{esc(og_img)}">
  <meta property="og:image:width" content="1200">
  <meta property="og:image:height" content="630">
  <meta property="og:image:alt" content="{esc(loc['og_alt'])}">
  <meta property="og:locale" content="{og_locale}">
  <meta property="og:locale:alternate" content="{og_alt_locale}">
  <meta property="og:see_also" content="{esc(companion_url)}">
  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:title" content="{esc(title)}">
  <meta name="twitter:description" content="{esc(description)}">
  <meta name="twitter:image" content="{esc(og_img)}">
  <meta name="twitter:image:alt" content="{esc(loc['og_alt'])}">
  <link rel="stylesheet" href="{prefix}style.css">
  <script type="application/ld+json">
{ld_json}
  </script>
</head>"""


def render_header(
    cfg: dict[str, Any],
    lang: str,
    rel_path: str,
    page_kind: str,
    counterpart_rel: str,
) -> str:
    loc = cfg["locales"][lang]
    nav = loc["nav"]
    prefix = asset_prefix(rel_path)
    home_href = f"{prefix}" if lang == "en" else f"{prefix}zh/"
    compare_href = f"{prefix}compare/" if lang == "en" else f"{prefix}zh/compare/"
    faq_href = f"{prefix}faq/" if lang == "en" else f"{prefix}zh/faq/"
    changelog_href = f"{prefix}changelog/" if lang == "en" else f"{prefix}zh/changelog/"
    switch_href = f"{prefix}{counterpart_rel.strip('/')}/" if counterpart_rel.strip("/") else f"{prefix}"
    switch_label = "中文" if lang == "en" else "English"
    switch_lang = "zh-Hans" if lang == "en" else "en"
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"
    dl_url = f"{repo_url}/releases/latest"

    def current(kind: str) -> str:
        return ' aria-current="page"' if page_kind == kind else ""

    return f"""\
<a class="skip-link" href="#main">{esc(nav['skip'])}</a>
<header class="site-header">
  <div class="container header-inner">
    <a class="brand" href="{home_href}">
      <img src="{prefix}assets/app-icon.png" width="30" height="30" alt="{esc(cfg['app_name'])} icon">
      <span>{esc(cfg['app_name'])}</span>
    </a>
    <nav class="site-nav" aria-label="{esc(nav['aria_label'])}">
      <a href="{home_href}"{current('home')}>{esc(nav['overview'])}</a>
      <a href="{compare_href}"{current('compare')}>{esc(nav['compare'])}</a>
      <a href="{faq_href}"{current('faq')}>{esc(nav['faq'])}</a>
      <a href="{changelog_href}"{current('changelog')}>{esc(nav['changelog'])}</a>
      <a href="{esc(repo_url)}">GitHub</a>
      <a href="{esc(dl_url)}">{esc(nav['download'])}</a>
      <a class="lang-switch" href="{switch_href}" hreflang="{switch_lang}">{switch_label}</a>
    </nav>
  </div>
</header>"""


def render_footer(cfg: dict[str, Any], meta: dict[str, str], lang: str, rel_path: str) -> str:
    loc = cfg["locales"][lang]
    prefix = asset_prefix(rel_path)
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"
    companion = cfg["companion"]
    comp_url = companion["site_url"] if lang == "en" else companion["site_url"].rstrip("/") + "/zh/"
    changelog_href = f"{prefix}changelog/" if lang == "en" else f"{prefix}zh/changelog/"
    f_copy = loc["footer"]

    return f"""\
<footer class="site-footer">
  <div class="container footer-grid">
    <div>
      <strong>{esc(cfg['app_name'])} {esc(meta['tag'])}</strong> · {esc(f_copy['tagline'])} ·
      <span>{esc(f_copy['updated'])} <time datetime="{esc(meta['date_modified'])}">{esc(meta['date_modified'])}</time></span>
    </div>
    <div class="footer-links">
      <a href="{esc(repo_url)}">GitHub</a>
      <a href="{esc(repo_url)}/blob/main/docs/{'GUIDE_EN.md' if lang == 'en' else 'GUIDE.md'}">{esc(f_copy['guide'])}</a>
      <a href="{esc(repo_url)}/blob/main/docs/SECURITY.md">{esc(f_copy['privacy'])}</a>
      <a href="{changelog_href}">{esc(f_copy['changelog'])}</a>
      <a href="{prefix}feed.xml">Atom</a>
      <a href="{prefix}llms.txt">llms.txt</a>
      <a href="{prefix}llms-full.txt">llms-full.txt</a>
      <a href="{prefix}sitemap.xml">sitemap.xml</a>
      <a href="{esc(comp_url)}">{esc(companion['name'])}</a>
      <a href="{esc(repo_url)}/blob/main/LICENSE">MIT</a>
    </div>
  </div>
</footer>"""


def render_home(cfg: dict[str, Any], meta: dict[str, str], lang: str) -> str:
    loc = cfg["locales"][lang]
    rel_path = "" if lang == "en" else "zh"
    counterpart_rel = "zh" if lang == "en" else ""
    prefix = asset_prefix(rel_path)
    base_url = cfg["site_url"].rstrip("/")
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"
    companion = cfg["companion"]
    comp_url = companion["site_url"] if lang == "en" else companion["site_url"].rstrip("/") + "/zh/"
    compare_href = f"{prefix}compare/" if lang == "en" else f"{prefix}zh/compare/"
    faq_href = f"{prefix}faq/" if lang == "en" else f"{prefix}zh/faq/"
    changelog_href = f"{prefix}changelog/" if lang == "en" else f"{prefix}zh/changelog/"

    home_faqs = loc["faqs"][:6]
    graph = [
        {
            "@type": "WebSite",
            "@id": f"{base_url}/#website",
            "name": cfg["app_name"],
            "url": f"{base_url}/",
            "inLanguage": ["en", "zh-Hans"],
        },
        {
            "@type": "WebPage",
            "@id": f"{page_url(base_url, rel_path)}#webpage",
            "url": page_url(base_url, rel_path),
            "name": loc["home_title"],
            "description": loc["home_description"],
            "inLanguage": loc["lang"],
            "datePublished": cfg["date_published"],
            "dateModified": meta["date_modified"],
            "isPartOf": {"@id": f"{base_url}/#website"},
            "about": {"@id": f"{base_url}/#software"},
            "primaryImageOfPage": f"{base_url}/assets/{loc['og_image']}",
        },
        build_software_schema(cfg, meta, lang),
        build_howto_schema(
            loc["howto_title"],
            loc["howto_desc"],
            loc["setup_steps"],
            f"{page_url(base_url, rel_path)}#install",
            meta["min_macos"],
        ),
        build_faq_schema(home_faqs),
    ]

    facts_html = "\n".join(
        f'        <div class="fact-item"><dt>{esc(f["label"])}</dt><dd>{esc(f["value"])}</dd></div>'
        for f in loc["facts"]
    )
    demos_html = "\n".join(
        f"""\
        <article class="card demo-card">
          <img src="{prefix}assets/{esc(d['img'])}" width="460" height="310" alt="{esc(d['alt'])}" loading="{'eager' if i == 0 else 'lazy'}" decoding="async">
          <h3>{esc(d['title'])}</h3>
          <p>{render_inline(d['body'])}</p>
        </article>"""
        for i, d in enumerate(loc["demos"])
    )
    features_html = "\n".join(
        f"""\
        <article class="card">
          <h3>{esc(feat['title'])}</h3>
          <p>{render_inline(feat['body'])}</p>
        </article>"""
        for feat in loc["features"]
    )

    guides_html = "\n".join(
        f"""\
        <article class="card">
          <h3><a href="{prefix}{('guides/' if lang == 'en' else 'zh/guides/') + esc(g['slug'])}/">{esc(g['h1'])}</a></h3>
          <p>{render_inline(g['card_summary'])}</p>
          <p><a href="{prefix}{('guides/' if lang == 'en' else 'zh/guides/') + esc(g['slug'])}/"><strong>{esc(loc['read_guide'])} →</strong></a></p>
        </article>"""
        for g in loc["guides"]
    )

    cmp_headers = "".join(f'<th scope="col">{esc(h)}</th>' for h in loc["compare_preview"]["headers"])
    cmp_rows = "\n".join(
        '          <tr' + (' class="highlight-row"' if idx == 0 else '') + '>'
        + "".join(f"<td>{render_inline(cell)}</td>" for cell in row)
        + "</tr>"
        for idx, row in enumerate(loc["compare_preview"]["rows"])
    )

    brew_cmd = "\n".join(cfg["brew_commands"])
    steps_html = "\n".join(
        f"          <li><strong>{esc(s['title'])}</strong> — {render_inline(s['body'])}</li>"
        for s in loc["setup_steps"]
    )
    privacy_html = "\n".join(f"        <li>{render_inline(item)}</li>" for item in loc["privacy_points"])
    faqs_html = "\n".join(
        f"""\
        <article class="faq-item">
          <h3>{esc(item['q'])}</h3>
          {"".join(f"<p>{render_inline(p)}</p>" for p in item['a'])}
        </article>"""
        for item in home_faqs
    )

    shot = loc["showcase"]
    head = render_head(
        cfg=cfg,
        meta=meta,
        lang=lang,
        rel_path=rel_path,
        en_rel="",
        zh_rel="zh",
        title=loc["home_title"],
        description=loc["home_description"],
        json_ld_graph=graph,
    )

    return f"""\
{head}
<body>
{render_header(cfg, lang, rel_path, 'home', counterpart_rel)}
<main id="main">
  <section class="hero">
    <div class="container">
      <div class="hero-head">
        <img class="hero-icon" src="{prefix}assets/app-icon.png" width="68" height="68" alt="{esc(cfg['app_name'])} macOS app icon" fetchpriority="high">
        <div class="badge-row">
          <span class="pill">{esc(meta['tag'])} · {esc(loc['badge_platform'])}</span>
          <span class="pill pill-ok">{esc(loc['badge_price'])}</span>
        </div>
      </div>
      <h1>{esc(loc['hero_h1'])}</h1>
      <div class="answer-box">
        <p>{render_inline(loc['answer_lead'])}</p>
        <p>{render_inline(loc['answer_sub'])}</p>
      </div>
      <div class="cta-row">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{esc(loc['cta_download'])} ({esc(meta['tag'])})</a>
        <a class="btn btn-secondary" href="#install">{esc(loc['cta_brew'])}</a>
        <a class="btn btn-secondary" href="{esc(repo_url)}">{esc(loc['cta_github'])}</a>
      </div>
      <dl class="facts-grid" aria-label="{esc(loc['facts_aria'])}">
{facts_html}
      </dl>
    </div>
  </section>

  <section class="section" aria-labelledby="how-it-works">
    <div class="container">
      <h2 id="how-it-works">{esc(loc['demos_title'])}</h2>
      <p class="section-lead">{render_inline(loc['demos_lead'])}</p>
      <div class="demo-grid">
{demos_html}
      </div>
    </div>
  </section>

  <section class="section" aria-labelledby="interface">
    <div class="container">
      <h2 id="interface">{esc(shot['heading'])}</h2>
      <p class="section-lead">{render_inline(shot['lead'])}</p>
      <figure class="showcase">
        <picture>
          <source media="(prefers-color-scheme: dark)" srcset="{prefix}assets/{esc(shot['dark'])}">
          <img src="{prefix}assets/{esc(shot['light'])}" width="{shot['width']}" height="{shot['height']}" alt="{esc(shot['alt'])}" loading="lazy" decoding="async">
        </picture>
        <figcaption>{render_inline(shot['caption'])}</figcaption>
      </figure>
    </div>
  </section>

  <section class="section" aria-labelledby="features">
    <div class="container">
      <h2 id="features">{esc(loc['features_title'])}</h2>
      <p class="section-lead">{render_inline(loc['features_lead'])}</p>
      <div class="feature-grid">
{features_html}
      </div>
    </div>
  </section>

  <section class="section" aria-labelledby="guides-heading">
    <div class="container">
      <h2 id="guides-heading">{esc(loc['guides_section_title'])}</h2>
      <p class="section-lead">{render_inline(loc['guides_section_lead'])}</p>
      <div class="guide-grid">
{guides_html}
      </div>
    </div>
  </section>

  <section class="section" aria-labelledby="comparison">
    <div class="container">
      <h2 id="comparison">{esc(loc['compare_preview']['title'])}</h2>
      <p class="section-lead">{render_inline(loc['compare_preview']['lead'])}</p>
      <div class="table-wrap">
        <table>
          <thead><tr>{cmp_headers}</tr></thead>
          <tbody>
{cmp_rows}
          </tbody>
        </table>
      </div>
      <p style="margin-top:14px;"><a href="{compare_href}"><strong>{esc(loc['compare_preview']['more_link'])} →</strong></a></p>
    </div>
  </section>

  <section class="section" id="install" aria-labelledby="install-heading">
    <div class="container">
      <h2 id="install-heading">{esc(loc['install_title'])}</h2>
      <p class="section-lead">{render_inline(loc['install_lead'])}</p>
      <div class="install-grid">
        <article class="card">
          <h3>{esc(loc['install_dmg_title'])}</h3>
          <p>{render_inline(loc['install_dmg_body'])}</p>
          <div class="cta-row" style="margin:16px 0 8px;">
            <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{esc(meta['dmg_name'])}</a>
            <a class="btn btn-secondary" href="{changelog_href}">{esc(loc['all_releases'])}</a>
          </div>
          <p class="sha-line">SHA-256: {esc(meta['sha256'])}</p>
        </article>
        <article class="card">
          <h3>{esc(loc['install_brew_title'])}</h3>
          <p>{render_inline(loc['install_brew_body'])}</p>
          <div class="code-block">
            <button class="copy-btn" type="button" data-copy="{esc(brew_cmd)}" data-copied="{esc(loc['copied'])}">{esc(loc['copy'])}</button>
            <pre><code>{esc(brew_cmd)}</code></pre>
          </div>
          <p>{render_inline(loc['install_brew_note'])}</p>
        </article>
      </div>
      <div class="callout" style="margin-top:18px;">
        <h3>{esc(loc['howto_title'])}</h3>
        <ol class="steps-list">
{steps_html}
        </ol>
      </div>
    </div>
  </section>

  <section class="section" aria-labelledby="privacy-heading">
    <div class="container">
      <div class="callout">
        <h2 id="privacy-heading">{esc(loc['privacy_title'])}</h2>
        <p class="section-lead" style="margin-bottom:0;">{render_inline(loc['privacy_lead'])}</p>
        <ul class="check-list">
{privacy_html}
        </ul>
      </div>
    </div>
  </section>

  <section class="section" aria-labelledby="faq-heading">
    <div class="container">
      <h2 id="faq-heading">{esc(loc['faq_section_title'])}</h2>
      <p class="section-lead">{render_inline(loc['faq_section_lead'])}</p>
      <div class="faq-list">
{faqs_html}
      </div>
      <p style="margin-top:16px;"><a href="{faq_href}"><strong>{esc(loc['faq_more_link'])} →</strong></a></p>
    </div>
  </section>

  <section class="section" aria-labelledby="companion-heading">
    <div class="container">
      <div class="companion-card">
        <h2 id="companion-heading">{esc(loc['companion_title'])}</h2>
        <p class="section-lead" style="margin-bottom:14px;">{render_inline(loc['companion_body'])}</p>
        <div class="cta-row" style="margin-bottom:0;">
          <a class="btn btn-primary" href="{esc(comp_url)}">{esc(loc['companion_cta'])}</a>
          <a class="btn btn-secondary" href="{esc(companion['repo_url'])}">{esc(companion['name'])} GitHub</a>
        </div>
        <a href="{esc(comp_url)}">
          <img src="{prefix}assets/{esc(loc['companion_svg'])}" width="800" height="276" alt="{esc(loc['companion_alt'])}" loading="lazy" decoding="async">
        </a>
      </div>
    </div>
  </section>
</main>
{render_footer(cfg, meta, lang, rel_path)}
{COPY_JS}
</body>
</html>
"""


def render_compare(cfg: dict[str, Any], meta: dict[str, str], lang: str) -> str:
    loc = cfg["locales"][lang]
    cmp_page = loc["compare_page"]
    rel_path = "compare" if lang == "en" else "zh/compare"
    counterpart_rel = "zh/compare" if lang == "en" else "compare"
    prefix = asset_prefix(rel_path)
    base_url = cfg["site_url"].rstrip("/")
    home_url = page_url(base_url, "" if lang == "en" else "zh")
    this_url = page_url(base_url, rel_path)
    home_href = f"{prefix}" if lang == "en" else f"{prefix}zh/"

    graph = [
        {
            "@type": "WebPage",
            "@id": f"{this_url}#webpage",
            "url": this_url,
            "name": cmp_page["title"],
            "description": cmp_page["description"],
            "inLanguage": loc["lang"],
            "datePublished": cfg["date_published"],
            "dateModified": meta["date_modified"],
            "isPartOf": {"@id": f"{base_url}/#website"},
            "about": {"@id": f"{base_url}/#software"},
        },
        build_breadcrumb_schema([
            (cfg["app_name"], home_url),
            (loc["nav"]["compare"], this_url),
        ]),
        build_software_schema(cfg, meta, lang),
        build_faq_schema(cmp_page["faqs"]),
    ]

    headers = "".join(f'<th scope="col">{esc(h)}</th>' for h in cmp_page["headers"])
    rows = "\n".join(
        '          <tr' + (' class="highlight-row"' if idx == 0 else '') + '>'
        + "".join(f"<td>{render_inline(cell)}</td>" for cell in row)
        + "</tr>"
        for idx, row in enumerate(cmp_page["rows"])
    )
    scenarios_html = "\n".join(
        f"""\
        <article class="card">
          <h3>{esc(s['title'])}</h3>
          <p>{render_inline(s['body'])}</p>
        </article>"""
        for s in cmp_page["scenarios"]
    )
    faqs_html = "\n".join(
        f"""\
        <article class="faq-item">
          <h3>{esc(item['q'])}</h3>
          {"".join(f"<p>{render_inline(p)}</p>" for p in item['a'])}
        </article>"""
        for item in cmp_page["faqs"]
    )

    head = render_head(
        cfg=cfg,
        meta=meta,
        lang=lang,
        rel_path=rel_path,
        en_rel="compare",
        zh_rel="zh/compare",
        title=cmp_page["title"],
        description=cmp_page["description"],
        json_ld_graph=graph,
    )

    return f"""\
{head}
<body>
{render_header(cfg, lang, rel_path, 'compare', counterpart_rel)}
<main id="main">
  <section class="hero">
    <div class="container">
      <nav class="breadcrumb" aria-label="Breadcrumb">
        <a href="{home_href}">{esc(cfg['app_name'])}</a>
        <span aria-hidden="true">/</span>
        <span>{esc(loc['nav']['compare'])}</span>
      </nav>
      <h1>{esc(cmp_page['h1'])}</h1>
      <div class="answer-box">
        <p>{render_inline(cmp_page['tldr'])}</p>
        <p>{render_inline(cmp_page['tldr_note'])}</p>
      </div>
    </div>
  </section>

  <section class="section" aria-labelledby="matrix-heading">
    <div class="container">
      <h2 id="matrix-heading">{esc(cmp_page['matrix_title'])}</h2>
      <p class="section-lead">{render_inline(cmp_page['matrix_lead'])}</p>
      <div class="table-wrap">
        <table>
          <thead><tr>{headers}</tr></thead>
          <tbody>
{rows}
          </tbody>
        </table>
      </div>
    </div>
  </section>

  <section class="section" aria-labelledby="choose-heading">
    <div class="container">
      <h2 id="choose-heading">{esc(cmp_page['choose_title'])}</h2>
      <div class="feature-grid">
{scenarios_html}
      </div>
    </div>
  </section>

  <section class="section" aria-labelledby="compare-faq-heading">
    <div class="container">
      <h2 id="compare-faq-heading">{esc(cmp_page['faq_title'])}</h2>
      <div class="faq-list">
{faqs_html}
      </div>
      <div class="cta-row" style="margin-top:24px;">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{esc(loc['cta_download'])} ({esc(meta['tag'])})</a>
        <a class="btn btn-secondary" href="{home_href}">{esc(cmp_page['back_home'])}</a>
      </div>
    </div>
  </section>
</main>
{render_footer(cfg, meta, lang, rel_path)}
</body>
</html>
"""


def render_faq_page(cfg: dict[str, Any], meta: dict[str, str], lang: str) -> str:
    loc = cfg["locales"][lang]
    faq_page = loc["faq_page"]
    rel_path = "faq" if lang == "en" else "zh/faq"
    counterpart_rel = "zh/faq" if lang == "en" else "faq"
    prefix = asset_prefix(rel_path)
    base_url = cfg["site_url"].rstrip("/")
    home_url = page_url(base_url, "" if lang == "en" else "zh")
    this_url = page_url(base_url, rel_path)
    home_href = f"{prefix}" if lang == "en" else f"{prefix}zh/"
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"

    graph = [
        {
            "@type": "WebPage",
            "@id": f"{this_url}#webpage",
            "url": this_url,
            "name": faq_page["title"],
            "description": faq_page["description"],
            "inLanguage": loc["lang"],
            "datePublished": cfg["date_published"],
            "dateModified": meta["date_modified"],
            "isPartOf": {"@id": f"{base_url}/#website"},
            "about": {"@id": f"{base_url}/#software"},
        },
        build_breadcrumb_schema([
            (cfg["app_name"], home_url),
            (loc["nav"]["faq"], this_url),
        ]),
        build_software_schema(cfg, meta, lang),
        build_faq_schema(loc["faqs"]),
    ]

    faqs_html = "\n".join(
        f"""\
        <article class="faq-item" id="{esc(item['id'])}">
          <h2>{esc(item['q'])}</h2>
          {"".join(f"<p>{render_inline(p)}</p>" for p in item['a'])}
        </article>"""
        for item in loc["faqs"]
    )

    head = render_head(
        cfg=cfg,
        meta=meta,
        lang=lang,
        rel_path=rel_path,
        en_rel="faq",
        zh_rel="zh/faq",
        title=faq_page["title"],
        description=faq_page["description"],
        json_ld_graph=graph,
    )

    return f"""\
{head}
<body>
{render_header(cfg, lang, rel_path, 'faq', counterpart_rel)}
<main id="main">
  <section class="hero">
    <div class="container">
      <nav class="breadcrumb" aria-label="Breadcrumb">
        <a href="{home_href}">{esc(cfg['app_name'])}</a>
        <span aria-hidden="true">/</span>
        <span>{esc(loc['nav']['faq'])}</span>
      </nav>
      <h1>{esc(faq_page['h1'])}</h1>
      <div class="answer-box">
        <p>{render_inline(faq_page['lead'])}</p>
      </div>
    </div>
  </section>

  <section class="section">
    <div class="container">
      <div class="faq-list">
{faqs_html}
      </div>
      <div class="cta-row" style="margin-top:24px;">
        <a class="btn btn-primary" href="{esc(repo_url)}/issues/new/choose">{esc(faq_page['issues_cta'])}</a>
        <a class="btn btn-secondary" href="{home_href}">{esc(faq_page['back_home'])}</a>
      </div>
    </div>
  </section>
</main>
{render_footer(cfg, meta, lang, rel_path)}
</body>
</html>
"""


def render_guide_page(cfg: dict[str, Any], meta: dict[str, str], lang: str, guide: dict[str, Any]) -> str:
    loc = cfg["locales"][lang]
    slug = guide["slug"]
    en_rel = f"guides/{slug}"
    zh_rel = f"zh/guides/{slug}"
    rel_path = en_rel if lang == "en" else zh_rel
    counterpart_rel = zh_rel if lang == "en" else en_rel
    prefix = asset_prefix(rel_path)
    base_url = cfg["site_url"].rstrip("/")
    home_url = page_url(base_url, "" if lang == "en" else "zh")
    this_url = page_url(base_url, rel_path)
    home_href = f"{prefix}" if lang == "en" else f"{prefix}zh/"
    compare_href = f"{prefix}compare/" if lang == "en" else f"{prefix}zh/compare/"

    graph: list[dict[str, Any]] = [
        {
            "@type": "TechArticle",
            "@id": f"{this_url}#article",
            "headline": guide["h1"],
            "name": guide["title"],
            "description": guide["description"],
            "url": this_url,
            "inLanguage": loc["lang"],
            "datePublished": cfg["date_published"],
            "dateModified": meta["date_modified"],
            "author": {
                "@type": "Person",
                "@id": f"https://github.com/{cfg['owner']}#person",
                "name": cfg["owner"],
                "url": f"https://github.com/{cfg['owner']}",
            },
            "image": f"{base_url}/assets/{loc['og_image']}",
            "about": {"@id": f"{base_url}/#software"},
            "isPartOf": {"@id": f"{base_url}/#website"},
            "proficiencyLevel": "Beginner",
        },
        build_breadcrumb_schema([
            (cfg["app_name"], home_url),
            (guide["breadcrumb"], this_url),
        ]),
        build_software_schema(cfg, meta, lang),
        build_howto_schema(
            guide["steps_title"],
            guide["description"],
            guide["steps"],
            f"{this_url}#steps",
            meta["min_macos"],
        ),
        build_faq_schema(guide["faqs"]),
    ]

    sections_html = "\n".join(
        f"""\
        <article class="card">
          <h3>{esc(sec['title'])}</h3>
          {"".join(f"<p>{render_inline(p)}</p>" for p in sec['paragraphs'])}
        </article>"""
        for sec in guide["sections"]
    )
    steps_html = "\n".join(
        f"          <li><strong>{esc(s['title'])}</strong> — {render_inline(s['body'])}</li>"
        for s in guide["steps"]
    )
    table_block = ""
    if guide.get("table"):
        t = guide["table"]
        ths = "".join(f'<th scope="col">{esc(h)}</th>' for h in t["headers"])
        trs = "\n".join(
            '            <tr' + (' class="highlight-row"' if idx == 0 else '') + '>'
            + "".join(f"<td>{render_inline(c)}</td>" for c in row)
            + "</tr>"
            for idx, row in enumerate(t["rows"])
        )
        table_block = f"""\
  <section class="section" aria-labelledby="guide-table">
    <div class="container">
      <h2 id="guide-table">{esc(t['title'])}</h2>
      <div class="table-wrap">
        <table>
          <thead><tr>{ths}</tr></thead>
          <tbody>
{trs}
          </tbody>
        </table>
      </div>
    </div>
  </section>"""

    faqs_html = "\n".join(
        f"""\
        <article class="faq-item">
          <h3>{esc(item['q'])}</h3>
          {"".join(f"<p>{render_inline(p)}</p>" for p in item['a'])}
        </article>"""
        for item in guide["faqs"]
    )

    brew_cmd = "\n".join(cfg["brew_commands"])
    head = render_head(
        cfg=cfg,
        meta=meta,
        lang=lang,
        rel_path=rel_path,
        en_rel=en_rel,
        zh_rel=zh_rel,
        title=guide["title"],
        description=guide["description"],
        json_ld_graph=graph,
        og_type="article",
    )

    return f"""\
{head}
<body>
{render_header(cfg, lang, rel_path, 'guide', counterpart_rel)}
<main id="main">
  <section class="hero">
    <div class="container">
      <nav class="breadcrumb" aria-label="Breadcrumb">
        <a href="{home_href}">{esc(cfg['app_name'])}</a>
        <span aria-hidden="true">/</span>
        <span>{esc(guide['breadcrumb'])}</span>
      </nav>
      <h1>{esc(guide['h1'])}</h1>
      <p class="meta-row">
        <span>{esc(cfg['app_name'])} {esc(meta['tag'])}</span>
        <span>·</span>
        <span>{esc(loc['footer']['updated'])} <time datetime="{esc(meta['date_modified'])}">{esc(meta['date_modified'])}</time></span>
        <span>·</span>
        <span>{esc(loc['badge_platform'])}</span>
      </p>
      <div class="answer-box">
        <p>{render_inline(guide['answer'])}</p>
        <p>{render_inline(guide['answer_sub'])}</p>
      </div>
      <div class="cta-row">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{esc(loc['cta_download'])} ({esc(meta['tag'])})</a>
        <a class="btn btn-secondary" href="{compare_href}">{esc(loc['nav']['compare'])}</a>
        <a class="btn btn-secondary" href="{home_href}">{esc(loc['nav']['overview'])}</a>
      </div>
    </div>
  </section>

  <section class="section" id="steps" aria-labelledby="steps-heading">
    <div class="container">
      <div class="callout">
        <h2 id="steps-heading">{esc(guide['steps_title'])}</h2>
        <ol class="steps-list">
{steps_html}
        </ol>
        <div class="code-block" style="margin-top:16px;">
          <button class="copy-btn" type="button" data-copy="{esc(brew_cmd)}" data-copied="{esc(loc['copied'])}">{esc(loc['copy'])}</button>
          <pre><code>{esc(brew_cmd)}</code></pre>
        </div>
      </div>
    </div>
  </section>

{table_block}

  <section class="section" aria-labelledby="deep-dive">
    <div class="container">
      <h2 id="deep-dive">{esc(guide['deep_dive_title'])}</h2>
      <div class="feature-grid">
{sections_html}
      </div>
    </div>
  </section>

  <section class="section" aria-labelledby="guide-faq">
    <div class="container">
      <h2 id="guide-faq">{esc(guide['faq_title'])}</h2>
      <div class="faq-list">
{faqs_html}
      </div>
    </div>
  </section>
</main>
{render_footer(cfg, meta, lang, rel_path)}
{COPY_JS}
</body>
</html>
"""


def render_changelog_page(
    cfg: dict[str, Any],
    meta: dict[str, str],
    lang: str,
    releases: list[dict[str, Any]],
) -> str:
    loc = cfg["locales"][lang]
    ch_copy = loc["changelog_page"]
    rel_path = "changelog" if lang == "en" else "zh/changelog"
    counterpart_rel = "zh/changelog" if lang == "en" else "changelog"
    prefix = asset_prefix(rel_path)
    base_url = cfg["site_url"].rstrip("/")
    home_url = page_url(base_url, "" if lang == "en" else "zh")
    this_url = page_url(base_url, rel_path)
    home_href = f"{prefix}" if lang == "en" else f"{prefix}zh/"
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"

    graph = [
        {
            "@type": "CollectionPage",
            "@id": f"{this_url}#webpage",
            "url": this_url,
            "name": ch_copy["title"],
            "description": ch_copy["description"],
            "inLanguage": loc["lang"],
            "datePublished": cfg["date_published"],
            "dateModified": meta["date_modified"],
            "isPartOf": {"@id": f"{base_url}/#website"},
            "about": {"@id": f"{base_url}/#software"},
        },
        build_breadcrumb_schema([
            (cfg["app_name"], home_url),
            (loc["nav"]["changelog"], this_url),
        ]),
        build_software_schema(cfg, meta, lang),
    ]

    items_html = []
    for rel in releases:
        notes = rel[lang]
        bullets = "\n".join(f"            <li>{render_inline(n)}</li>" for n in notes)
        rel_url = f"{repo_url}/releases/tag/{rel['tag']}"
        items_html.append(
            f"""\
        <article class="release-item" id="{esc(rel['tag'])}">
          <div class="release-head">
            <h2><a href="{esc(rel_url)}">{esc(cfg['app_name'])} {esc(rel['tag'])}</a></h2>
            <span class="pill"><time datetime="{esc(rel['date'])}">{esc(rel['date'])}</time></span>
          </div>
          <ul>
{bullets}
          </ul>
        </article>"""
        )

    head = render_head(
        cfg=cfg,
        meta=meta,
        lang=lang,
        rel_path=rel_path,
        en_rel="changelog",
        zh_rel="zh/changelog",
        title=ch_copy["title"],
        description=ch_copy["description"],
        json_ld_graph=graph,
    )

    return f"""\
{head}
<body>
{render_header(cfg, lang, rel_path, 'changelog', counterpart_rel)}
<main id="main">
  <section class="hero">
    <div class="container">
      <nav class="breadcrumb" aria-label="Breadcrumb">
        <a href="{home_href}">{esc(cfg['app_name'])}</a>
        <span aria-hidden="true">/</span>
        <span>{esc(loc['nav']['changelog'])}</span>
      </nav>
      <h1>{esc(ch_copy['h1'])}</h1>
      <div class="answer-box">
        <p>{render_inline(ch_copy['lead'])}</p>
      </div>
      <div class="cta-row">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{esc(loc['cta_download'])} ({esc(meta['tag'])})</a>
        <a class="btn btn-secondary" href="{prefix}feed.xml">{esc(ch_copy['atom_cta'])}</a>
        <a class="btn btn-secondary" href="{esc(repo_url)}/releases">GitHub Releases</a>
      </div>
    </div>
  </section>

  <section class="section">
    <div class="container">
      <div class="release-list">
{chr(10).join(items_html)}
      </div>
    </div>
  </section>
</main>
{render_footer(cfg, meta, lang, rel_path)}
</body>
</html>
"""


def render_404(cfg: dict[str, Any], meta: dict[str, str]) -> str:
    base_url = cfg["site_url"].rstrip("/")
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"
    return f"""\
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>404 — {esc(cfg['app_name'])}</title>
  <meta name="robots" content="noindex, follow">
  <link rel="icon" type="image/png" href="{esc(base_url)}/assets/app-icon.png">
  <link rel="stylesheet" href="{esc(base_url)}/style.css">
</head>
<body>
<main class="container" style="padding:84px 24px; max-width:680px;">
  <h1>404 · Page not found</h1>
  <p class="section-lead">The page you requested does not exist. Choose a language below to return to {esc(cfg['app_name'])} ({esc(meta['tag'])}).</p>
  <div class="cta-row">
    <a class="btn btn-primary" href="{esc(base_url)}/">English Home</a>
    <a class="btn btn-secondary" href="{esc(base_url)}/zh/">中文主页</a>
    <a class="btn btn-secondary" href="{esc(repo_url)}">GitHub</a>
  </div>
</main>
</body>
</html>
"""


def render_robots(cfg: dict[str, Any]) -> str:
    base_url = cfg["site_url"].rstrip("/")
    ai_agents = [
        "Googlebot",
        "Bingbot",
        "Applebot",
        "Applebot-Extended",
        "GPTBot",
        "OAI-SearchBot",
        "ChatGPT-User",
        "PerplexityBot",
        "Perplexity-User",
        "ClaudeBot",
        "Claude-SearchBot",
        "Claude-User",
        "anthropic-ai",
        "Google-Extended",
        "DuckAssistBot",
        "Meta-ExternalAgent",
        "Baiduspider",
        "Bytespider",
    ]
    lines = [
        f"# {cfg['app_name']} — Search & AI Retrieval Crawler Policy",
        f"# LLM-friendly index: {base_url}/llms.txt",
        f"# Full Markdown handbook: {base_url}/llms-full.txt",
        f"# Atom release feed: {base_url}/feed.xml",
        "",
        "User-agent: *",
        "Allow: /",
        "",
    ]
    for bot in ai_agents:
        lines.extend([f"User-agent: {bot}", "Allow: /", ""])
    lines.append(f"Sitemap: {base_url}/sitemap.xml")
    return "\n".join(lines) + "\n"


def route_pairs(cfg: dict[str, Any]) -> list[tuple[str, str, str]]:
    pairs: list[tuple[str, str, str]] = [
        ("", "zh", "1.0"),
        ("compare", "zh/compare", "0.9"),
        ("faq", "zh/faq", "0.9"),
        ("changelog", "zh/changelog", "0.8"),
    ]
    for g in cfg["locales"]["en"]["guides"]:
        slug = g["slug"]
        pairs.append((f"guides/{slug}", f"zh/guides/{slug}", "0.9"))
    return pairs


def render_sitemap(cfg: dict[str, Any], meta: dict[str, str]) -> str:
    base_url = cfg["site_url"].rstrip("/")
    entries = []
    for en_rel, zh_rel, prio in route_pairs(cfg):
        en_u = page_url(base_url, en_rel)
        zh_u = page_url(base_url, zh_rel)
        for loc_u in (en_u, zh_u):
            entries.append(
                f"""  <url>
    <loc>{esc(loc_u)}</loc>
    <lastmod>{esc(meta['date_modified'])}</lastmod>
    <changefreq>monthly</changefreq>
    <priority>{prio}</priority>
    <xhtml:link rel="alternate" hreflang="en" href="{esc(en_u)}" />
    <xhtml:link rel="alternate" hreflang="zh-Hans" href="{esc(zh_u)}" />
    <xhtml:link rel="alternate" hreflang="x-default" href="{esc(en_u)}" />
  </url>"""
            )
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"\n'
        '        xmlns:xhtml="http://www.w3.org/1999/xhtml">\n'
        + "\n".join(entries)
        + "\n</urlset>\n"
    )


def render_atom_feed(cfg: dict[str, Any], meta: dict[str, str], releases: list[dict[str, Any]]) -> str:
    base_url = cfg["site_url"].rstrip("/")
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"
    entries_xml = []
    for rel in releases:
        rel_url = f"{repo_url}/releases/tag/{rel['tag']}"
        summary_en = " ".join(strip_md(x) for x in rel["en"])
        summary_zh = " ".join(strip_md(x) for x in rel["zh"])
        combined = f"{summary_en}\n\n{summary_zh}" if summary_zh != summary_en else summary_en
        entries_xml.append(
            f"""  <entry>
    <title>{esc(cfg['app_name'])} {esc(rel['tag'])}</title>
    <link href="{esc(rel_url)}" />
    <id>{esc(rel_url)}</id>
    <updated>{esc(rel['date'])}T00:00:00Z</updated>
    <summary>{esc(combined)}</summary>
  </entry>"""
        )

    return f"""<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>{esc(cfg['app_name'])} Releases</title>
  <subtitle>{esc(strip_md(cfg['locales']['en']['home_description']))}</subtitle>
  <link href="{esc(base_url)}/feed.xml" rel="self" type="application/atom+xml" />
  <link href="{esc(base_url)}/" rel="alternate" type="text/html" />
  <id>{esc(base_url)}/</id>
  <updated>{esc(meta['date_modified'])}T00:00:00Z</updated>
  <author>
    <name>{esc(cfg['owner'])}</name>
    <uri>https://github.com/{esc(cfg['owner'])}</uri>
  </author>
{chr(10).join(entries_xml)}
</feed>
"""


def render_manifest(cfg: dict[str, Any]) -> str:
    base_url = cfg["site_url"].rstrip("/")
    return json.dumps(
        {
            "name": cfg["app_name"],
            "short_name": cfg["app_name"],
            "description": strip_md(cfg["locales"]["en"]["home_description"]),
            "start_url": f"{base_url}/",
            "display": "standalone",
            "background_color": "#f6f9fe",
            "theme_color": "#0284c7",
            "icons": [
                {
                    "src": "assets/app-icon.png",
                    "sizes": "512x512",
                    "type": "image/png",
                }
            ],
        },
        ensure_ascii=False,
        indent=2,
    ) + "\n"


def md_table(headers: list[str], rows: list[list[str]]) -> str:
    sep = ["---"] * len(headers)
    lines = ["| " + " | ".join(headers) + " |", "| " + " | ".join(sep) + " |"]
    for r in rows:
        lines.append("| " + " | ".join(strip_md(c) for c in r) + " |")
    return "\n".join(lines)


def render_page_markdown(
    cfg: dict[str, Any],
    meta: dict[str, str],
    lang: str,
    kind: str,
    *,
    guide: dict[str, Any] | None = None,
    releases: list[dict[str, Any]] | None = None,
) -> str:
    """Clean, zero-HTML Markdown mirror for AI agents & RAG pipelines."""
    loc = cfg["locales"][lang]
    base_url = cfg["site_url"].rstrip("/")
    brew = "\n".join(cfg["brew_commands"])

    if kind == "home":
        facts = "\n".join(f"- **{f['label']}**: {f['value']}" for f in loc["facts"])
        demos = "\n".join(f"- **{d['title']}**: {strip_md(d['body'])}" for d in loc["demos"])
        feats = "\n".join(f"- **{f['title']}**: {strip_md(f['body'])}" for f in loc["features"])
        return f"""# {loc['hero_h1']}

> {strip_md(loc['answer_lead'])}

- **Canonical URL**: {page_url(base_url, '' if lang == 'en' else 'zh')}
- **Version**: {meta['tag']} ({meta['date_modified']})
- **Download**: {meta['dmg_url']} (`SHA-256: {meta['sha256']}`)

## Specifications

{facts}

## Core Workflow

{demos}

## Features

{feats}

## Install via Homebrew

```bash
{brew}
```
"""

    if kind == "compare":
        c = loc["compare_page"]
        tbl = md_table(c["headers"], c["rows"])
        sc = "\n".join(f"- **{s['title']}**: {strip_md(s['body'])}" for s in c["scenarios"])
        return f"""# {c['h1']}

> {strip_md(c['tldr'])}

- **Canonical URL**: {page_url(base_url, 'compare' if lang == 'en' else 'zh/compare')}
- **Updated**: {meta['date_modified']}

## {c['matrix_title']}

{tbl}

## {c['choose_title']}

{sc}
"""

    if kind == "faq":
        fp = loc["faq_page"]
        qs = "\n\n".join(
            f"## {item['q']}\n\n" + "\n\n".join(strip_md(p) for p in item["a"])
            for item in loc["faqs"]
        )
        return f"""# {fp['h1']}

> {strip_md(fp['lead'])}

- **Canonical URL**: {page_url(base_url, 'faq' if lang == 'en' else 'zh/faq')}
- **Updated**: {meta['date_modified']}

{qs}
"""

    if kind == "changelog":
        cp = loc["changelog_page"]
        blocks = []
        for r in (releases or []):
            bullets = "\n".join(f"- {strip_md(n)}" for n in r[lang])
            blocks.append(f"## {cfg['app_name']} {r['tag']} ({r['date']})\n\n{bullets}")
        return f"""# {cp['h1']}

> {strip_md(cp['lead'])}

- **Canonical URL**: {page_url(base_url, 'changelog' if lang == 'en' else 'zh/changelog')}
- **Atom Feed**: {base_url}/feed.xml

{chr(10).join(blocks)}
"""

    assert guide is not None
    steps = "\n".join(f"{i+1}. **{s['title']}**: {strip_md(s['body'])}" for i, s in enumerate(guide["steps"]))
    secs = "\n\n".join(
        f"### {s['title']}\n\n" + "\n\n".join(strip_md(p) for p in s["paragraphs"])
        for s in guide["sections"]
    )
    tbl_md = ""
    if guide.get("table"):
        t = guide["table"]
        tbl_md = f"\n## {t['title']}\n\n" + md_table(t["headers"], t["rows"]) + "\n"
    faqs = "\n\n".join(
        f"### {item['q']}\n\n" + "\n\n".join(strip_md(p) for p in item["a"])
        for item in guide["faqs"]
    )
    rel_p = f"guides/{guide['slug']}" if lang == "en" else f"zh/guides/{guide['slug']}"
    return f"""# {guide['h1']}

> {strip_md(guide['answer'])}

- **Canonical URL**: {page_url(base_url, rel_p)}
- **Version**: {meta['tag']} ({meta['date_modified']})

## {guide['steps_title']}

{steps}
{tbl_md}
## {guide['deep_dive_title']}

{secs}

## {guide['faq_title']}

{faqs}
"""


def render_llms_txt(cfg: dict[str, Any], meta: dict[str, str]) -> str:
    base_url = cfg["site_url"].rstrip("/")
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"
    en = cfg["locales"]["en"]
    zh = cfg["locales"]["zh"]
    companion = cfg["companion"]
    brew = "\n".join(cfg["brew_commands"])

    facts_lines = "\n".join(f"- **{f['label']}**: {f['value']}" for f in en["facts"])
    feature_lines = "\n".join(f"- **{f['title']}**: {strip_md(f['body'])}" for f in en["features"])

    guide_lines = []
    for g_en, g_zh in zip(en["guides"], zh["guides"]):
        slug = g_en["slug"]
        guide_lines.append(
            f"- [{g_en['h1']}]({base_url}/guides/{slug}/) ([Markdown]({base_url}/guides/{slug}/index.md)): {strip_md(g_en['card_summary'])}"
        )
        guide_lines.append(
            f"- [{g_zh['h1']}]({base_url}/zh/guides/{slug}/) ([Markdown]({base_url}/zh/guides/{slug}/index.md)): {strip_md(g_zh['card_summary'])}"
        )

    return f"""# {cfg['app_name']}

> {strip_md(en['answer_lead'])}

## Verified Specifications

{facts_lines}
- **Bundle Identifier**: `{meta['bundle_id']}`
- **Latest Release**: `{meta['tag']}` ({meta['date_modified']})
- **Direct Download**: {meta['dmg_url']}
- **DMG SHA-256**: `{meta['sha256']}`

## Quick Install (Homebrew Cask)

```bash
{brew}
```

## Key Capabilities

{feature_lines}

## Primary Pages (HTML & Clean Markdown Mirrors)

- [Official Website (English)]({base_url}/) ([Markdown]({base_url}/index.md)): Overview, animated demos, verified specs, installation, and FAQ
- [Official Website (简体中文)]({base_url}/zh/) ([Markdown]({base_url}/zh/index.md)): 中文官网主页、功能演示、安装与常见问题
- [Comparison & Alternatives (English)]({base_url}/compare/) ([Markdown]({base_url}/compare/index.md)): Side-by-side matrix comparing {cfg['app_name']} with native macOS and comparable utilities
- [同类工具对比（简体中文）]({base_url}/zh/compare/) ([Markdown]({base_url}/zh/compare/index.md)): 与 macOS 原生行为及同类工具的客观功能对比
- [FAQ & Troubleshooting (English)]({base_url}/faq/) ([Markdown]({base_url}/faq/index.md)): Complete questions on Accessibility permission, Gatekeeper, compatibility, and troubleshooting
- [常见问题与排查（简体中文）]({base_url}/zh/faq/) ([Markdown]({base_url}/zh/faq/index.md)): 权限隐私、自签名打开、常见排查与卸载指南
- [Release Changelog (English)]({base_url}/changelog/) · [更新日志（中文）]({base_url}/zh/changelog/) · [Atom Feed]({base_url}/feed.xml)
- [Complete Single-File Handbook]({base_url}/llms-full.txt): Full bilingual knowledge base for AI assistants and RAG pipelines

## Workflow & Troubleshooting Guides

{chr(10).join(guide_lines)}

## Repository Documentation

- [GitHub Repository]({repo_url}): Source code (native Swift, zero external package dependencies)
- [User Guide (English)]({repo_url}/blob/main/docs/GUIDE_EN.md): Setup, settings, shortcuts, and troubleshooting
- [使用指南（中文）]({repo_url}/blob/main/docs/GUIDE.md): 完整中文安装与设置指南
- [Security & Privacy]({repo_url}/blob/main/docs/SECURITY.md): Exact Accessibility event scope, local storage, and source audit map
- [Homebrew & SHA-256 Verification]({repo_url}/blob/main/docs/HOMEBREW.md): Tap, upgrade, uninstall, and checksum verification
- [Changelog]({repo_url}/blob/main/docs/CHANGELOG.md): Release history and technical notes
- [Homebrew Cask Definition]({repo_url}/blob/main/Casks/{cfg['cask_name']}.rb): Version, URL, SHA-256, and zap paths

## Companion App

- [{companion['name']}]({companion['site_url']}): {companion['llms_summary']} ([GitHub]({companion['repo_url']}), [llms.txt]({companion['site_url'].rstrip('/')}/llms.txt))
"""


def render_llms_full_txt(cfg: dict[str, Any], meta: dict[str, str], releases: list[dict[str, Any]]) -> str:
    base_url = cfg["site_url"].rstrip("/")
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"
    en = cfg["locales"]["en"]
    zh = cfg["locales"]["zh"]
    companion = cfg["companion"]
    brew = "\n".join(cfg["brew_commands"])

    en_demos = "\n".join(f"- **{d['title']}**: {strip_md(d['body'])}" for d in en["demos"])
    en_feats = "\n".join(f"- **{f['title']}**: {strip_md(f['body'])}" for f in en["features"])
    en_steps = "\n".join(f"{i+1}. **{s['title']}**: {strip_md(s['body'])}" for i, s in enumerate(en["setup_steps"]))
    en_priv = "\n".join(f"- {strip_md(p)}" for p in en["privacy_points"])
    en_faqs = "\n\n".join(
        f"### {item['q']}\n\n" + "\n\n".join(strip_md(p) for p in item["a"])
        for item in en["faqs"]
    )
    en_cmp_table = md_table(en["compare_page"]["headers"], en["compare_page"]["rows"])
    en_scenarios = "\n".join(f"- **{s['title']}**: {strip_md(s['body'])}" for s in en["compare_page"]["scenarios"])
    en_guides = "\n\n".join(
        f"### {g['h1']}\n\n{strip_md(g['answer'])}\n\n"
        + "\n".join(f"- **{s['title']}**: {strip_md(s['body'])}" for s in g["steps"])
        for g in en["guides"]
    )

    zh_faqs = "\n\n".join(
        f"### {item['q']}\n\n" + "\n\n".join(strip_md(p) for p in item["a"])
        for item in zh["faqs"]
    )
    zh_cmp_table = md_table(zh["compare_page"]["headers"], zh["compare_page"]["rows"])
    zh_guides = "\n\n".join(
        f"### {g['h1']}\n\n{strip_md(g['answer'])}"
        for g in zh["guides"]
    )
    recent_rel = "\n".join(
        f"- **{r['tag']} ({r['date']})**: " + " ".join(strip_md(x) for x in r["en"][:2])
        for r in releases[:5]
    )

    return f"""# {cfg['app_name']} — Complete Reference (English & 简体中文)

> {strip_md(en['answer_lead'])}
>
> 中文简介：{strip_md(zh['answer_lead'])}

- **Official Website**: {base_url}/ (EN) | {base_url}/zh/ (中文)
- **GitHub Repository**: {repo_url}
- **Author**: {cfg['owner']} (https://github.com/{cfg['owner']})
- **License**: MIT License (Free & Open Source, $0)
- **Current Version**: {meta['tag']} (Updated {meta['date_modified']})
- **Bundle ID**: `{meta['bundle_id']}`
- **System Requirements**: macOS {meta['min_macos']}+ (Ventura, Sonoma, Sequoia, Tahoe), Universal Binary (Apple Silicon & Intel)
- **Installer**: {meta['dmg_url']} ({cfg['dmg_size']})
- **SHA-256**: `{meta['sha256']}`
- **Atom Feed**: {base_url}/feed.xml
- **External Dependencies**: 0 (pure Swift / AppKit / SwiftUI)
- **Network / Telemetry**: 100% offline, 0 network requests, 0 analytics, 0 crash uploads

## Core Modes & Workflow

{en_demos}

## Key Features

{en_feats}

## Workflow Guides (English)

{en_guides}

## Installation & First-Time Setup

### Direct Download

Download `{meta['dmg_name']}` from {meta['dmg_url']}, drag `{cfg['app_name']}.app` to `/Applications`, and launch.

### Homebrew Cask

```bash
{brew}
```

### Accessibility Onboarding

{en_steps}

## Privacy & Security Architecture

{en_priv}

## Comparison with Alternatives

{strip_md(en['compare_page']['tldr'])}

{en_cmp_table}

### Who Should Choose What

{en_scenarios}

## Recent Releases

{recent_rel}

## Frequently Asked Questions (English)

{en_faqs}

## 同类工具对比（简体中文）

{strip_md(zh['compare_page']['tldr'])}

{zh_cmp_table}

## 常见场景指南（简体中文）

{zh_guides}

## 常见问题与排查（简体中文）

{zh_faqs}

## Companion App

**{companion['name']}** ({companion['site_url']} · {companion['repo_url']}): {companion['llms_summary']}
"""


class PageValidator(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.title_chunks: list[str] = []
        self.in_title = False
        self.in_ldjson = False
        self.ldjson_chunks: list[str] = []
        self.json_lds: list[str] = []
        self.metas: dict[str, str] = {}
        self.canonicals: list[str] = []
        self.hreflangs: dict[str, str] = {}
        self.md_alternates: list[str] = []
        self.local_refs: list[str] = []
        self.h1_count = 0

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        ad = {k: (v or "") for k, v in attrs}
        if tag == "title":
            self.in_title = True
        elif tag == "h1":
            self.h1_count += 1
        elif tag == "meta":
            key = ad.get("name") or ad.get("property") or ""
            if key:
                self.metas[key] = ad.get("content", "")
        elif tag == "link":
            rel = ad.get("rel", "")
            href = ad.get("href", "")
            if rel == "canonical":
                self.canonicals.append(href)
            elif rel == "alternate" and ad.get("hreflang"):
                self.hreflangs[ad["hreflang"]] = href
            elif rel == "alternate" and ad.get("type") == "text/markdown":
                self.md_alternates.append(href)
            elif rel in ("stylesheet", "icon", "apple-touch-icon", "manifest") and href:
                self.local_refs.append(href)
        elif tag == "script" and ad.get("type") == "application/ld+json":
            self.in_ldjson = True
            self.ldjson_chunks = []
        elif tag in ("img", "source"):
            ref = ad.get("src") or ad.get("srcset") or ""
            if ref:
                self.local_refs.append(ref)
        elif tag == "a":
            href = ad.get("href", "")
            if href:
                self.local_refs.append(href)

    def handle_endtag(self, tag: str) -> None:
        if tag == "title":
            self.in_title = False
        elif tag == "script" and self.in_ldjson:
            self.in_ldjson = False
            self.json_lds.append("".join(self.ldjson_chunks))

    def handle_data(self, data: str) -> None:
        if self.in_title:
            self.title_chunks.append(data)
        elif self.in_ldjson:
            self.ldjson_chunks.append(data)


def validate_site(out_dir: Path, cfg: dict[str, Any], meta: dict[str, str]) -> list[str]:
    errors: list[str] = []
    expected_html = [
        "index.html",
        "zh/index.html",
        "compare/index.html",
        "zh/compare/index.html",
        "faq/index.html",
        "zh/faq/index.html",
        "changelog/index.html",
        "zh/changelog/index.html",
    ]
    for g in cfg["locales"]["en"]["guides"]:
        expected_html.append(f"guides/{g['slug']}/index.html")
        expected_html.append(f"zh/guides/{g['slug']}/index.html")

    for rel in expected_html:
        path = out_dir / rel
        md_mirror = path.with_suffix(".md")
        if not path.exists():
            errors.append(f"Missing HTML page: {rel}")
            continue
        if not md_mirror.exists() or md_mirror.stat().st_size == 0:
            errors.append(f"Missing/empty Markdown mirror: {md_mirror.relative_to(out_dir)}")

        parser = PageValidator()
        parser.feed(path.read_text(encoding="utf-8"))
        title = "".join(parser.title_chunks).strip()
        if not title:
            errors.append(f"{rel}: empty <title>")
        if parser.h1_count != 1:
            errors.append(f"{rel}: expected exactly 1 <h1>, found {parser.h1_count}")
        for mkey in ("description", "robots", "og:title", "og:description", "og:image", "og:see_also", "twitter:card"):
            if not parser.metas.get(mkey):
                errors.append(f"{rel}: missing meta {mkey}")
        if len(parser.canonicals) != 1:
            errors.append(f"{rel}: expected 1 canonical link, found {len(parser.canonicals)}")
        if len(parser.md_alternates) != 1:
            errors.append(f"{rel}: expected 1 text/markdown alternate link")
        for hl in ("en", "zh-Hans", "x-default"):
            if hl not in parser.hreflangs:
                errors.append(f"{rel}: missing hreflang={hl}")
        if not parser.json_lds:
            errors.append(f"{rel}: missing JSON-LD script")
        for idx, blob in enumerate(parser.json_lds):
            try:
                parsed = json.loads(blob)
                if parsed.get("@context") != "https://schema.org" or not parsed.get("@graph"):
                    errors.append(f"{rel}: JSON-LD #{idx} missing @context or @graph")
            except json.JSONDecodeError as exc:
                errors.append(f"{rel}: invalid JSON-LD #{idx}: {exc}")

        for ref in parser.local_refs:
            if ref.startswith(("http://", "https://", "mailto:", "#")):
                continue
            clean_ref = ref.split("#", 1)[0].split("?", 1)[0]
            if not clean_ref:
                continue
            target = (path.parent / clean_ref).resolve()
            if target.is_dir():
                target = target / "index.html"
            if not target.exists():
                errors.append(f"{rel}: broken local link/asset '{ref}' -> {target}")

    # Validate sitemap.xml
    sm_path = out_dir / "sitemap.xml"
    if not sm_path.exists():
        errors.append("Missing sitemap.xml")
    else:
        try:
            tree = ET.parse(sm_path)
            urls = tree.findall("{http://www.sitemaps.org/schemas/sitemap/0.9}url")
            if len(urls) != len(expected_html):
                errors.append(f"sitemap.xml: expected {len(expected_html)} <url> entries, got {len(urls)}")
        except ET.ParseError as exc:
            errors.append(f"sitemap.xml invalid XML: {exc}")

    # Validate Atom feed.xml
    feed_path = out_dir / "feed.xml"
    if not feed_path.exists():
        errors.append("Missing feed.xml")
    else:
        try:
            ftree = ET.parse(feed_path)
            fentries = ftree.findall("{http://www.w3.org/2005/Atom}entry")
            if not fentries:
                errors.append("feed.xml has 0 Atom <entry> items")
        except ET.ParseError as exc:
            errors.append(f"feed.xml invalid XML: {exc}")

    # Validate manifest.webmanifest
    mf_path = out_dir / "manifest.webmanifest"
    if not mf_path.exists():
        errors.append("Missing manifest.webmanifest")
    else:
        try:
            json.loads(mf_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            errors.append(f"manifest.webmanifest invalid JSON: {exc}")

    for fname in ("robots.txt", "llms.txt", "llms-full.txt", ".nojekyll", "404.html", "style.css"):
        fpath = out_dir / fname
        if not fpath.exists():
            errors.append(f"Missing {fname}")
        elif fname != ".nojekyll" and fpath.stat().st_size == 0:
            errors.append(f"Empty {fname}")

    llms_text = (out_dir / "llms.txt").read_text(encoding="utf-8")
    if meta["tag"] not in llms_text:
        errors.append(f"llms.txt missing current release tag {meta['tag']}")

    return errors


def main() -> int:
    ap = argparse.ArgumentParser(description="Build bilingual GEO/SEO static site from SSOT metadata.")
    ap.add_argument("--out", default="_site", help="Output directory (default: _site)")
    ap.add_argument("--sync-root", action="store_true", help="Also write llms.txt and llms-full.txt to repo root")
    ap.add_argument("--check", action="store_true", help="Run static SEO/GEO/link validation after building")
    args = ap.parse_args()

    root = Path(__file__).resolve().parent.parent
    content_path = root / "site" / "content.json"
    raw_cfg = json.loads(content_path.read_text(encoding="utf-8"))
    meta = load_live_meta(root, raw_cfg)
    cfg = interpolate(raw_cfg, meta)
    releases = parse_changelog(root, max_items=10)

    out_dir = Path(args.out)
    if not out_dir.is_absolute():
        out_dir = root / out_dir

    if out_dir.exists():
        shutil.rmtree(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    assets_src = root / "docs" / "assets"
    assets_dst = out_dir / "assets"
    shutil.copytree(assets_src, assets_dst)

    files: dict[str, str] = {
        ".nojekyll": "",
        "style.css": STYLE_CSS,
        "manifest.webmanifest": render_manifest(cfg),
        "index.html": render_home(cfg, meta, "en"),
        "index.md": render_page_markdown(cfg, meta, "en", "home"),
        "zh/index.html": render_home(cfg, meta, "zh"),
        "zh/index.md": render_page_markdown(cfg, meta, "zh", "home"),
        "compare/index.html": render_compare(cfg, meta, "en"),
        "compare/index.md": render_page_markdown(cfg, meta, "en", "compare"),
        "zh/compare/index.html": render_compare(cfg, meta, "zh"),
        "zh/compare/index.md": render_page_markdown(cfg, meta, "zh", "compare"),
        "faq/index.html": render_faq_page(cfg, meta, "en"),
        "faq/index.md": render_page_markdown(cfg, meta, "en", "faq"),
        "zh/faq/index.html": render_faq_page(cfg, meta, "zh"),
        "zh/faq/index.md": render_page_markdown(cfg, meta, "zh", "faq"),
        "changelog/index.html": render_changelog_page(cfg, meta, "en", releases),
        "changelog/index.md": render_page_markdown(cfg, meta, "en", "changelog", releases=releases),
        "zh/changelog/index.html": render_changelog_page(cfg, meta, "zh", releases),
        "zh/changelog/index.md": render_page_markdown(cfg, meta, "zh", "changelog", releases=releases),
        "404.html": render_404(cfg, meta),
        "robots.txt": render_robots(cfg),
        "sitemap.xml": render_sitemap(cfg, meta),
        "feed.xml": render_atom_feed(cfg, meta, releases),
        "llms.txt": render_llms_txt(cfg, meta),
        "llms-full.txt": render_llms_full_txt(cfg, meta, releases),
    }

    for g_en in cfg["locales"]["en"]["guides"]:
        slug = g_en["slug"]
        files[f"guides/{slug}/index.html"] = render_guide_page(cfg, meta, "en", g_en)
        files[f"guides/{slug}/index.md"] = render_page_markdown(cfg, meta, "en", "guide", guide=g_en)
    for g_zh in cfg["locales"]["zh"]["guides"]:
        slug = g_zh["slug"]
        files[f"zh/guides/{slug}/index.html"] = render_guide_page(cfg, meta, "zh", g_zh)
        files[f"zh/guides/{slug}/index.md"] = render_page_markdown(cfg, meta, "zh", "guide", guide=g_zh)

    for rel, content in files.items():
        target = out_dir / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content, encoding="utf-8")

    if args.sync_root:
        (root / "llms.txt").write_text(files["llms.txt"], encoding="utf-8")
        (root / "llms-full.txt").write_text(files["llms-full.txt"], encoding="utf-8")

    print(f"Built {cfg['app_name']} {meta['tag']} site -> {out_dir} ({len(files)} generated files)")

    if args.check:
        errors = validate_site(out_dir, cfg, meta)
        if errors:
            for err in errors:
                print(f"ERROR: {err}", file=sys.stderr)
            return 1
        n_pages = 8 + 2 * len(cfg["locales"]["en"]["guides"])
        print(
            f"Validation passed: {n_pages} HTML + {n_pages} .md mirrors, JSON-LD, hreflang, sitemap.xml, feed.xml, manifest, llms.txt OK"
        )

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
