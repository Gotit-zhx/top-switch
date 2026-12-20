#!/usr/bin/env python3
"""SSOT static website, JSON-LD, sitemap.xml, Atom feed, .md mirrors, and llms.txt generator.

Original "macOS Screen-Edge Glass & Bento" visual architecture: deep midnight carbon
canvas (#06080E), architectural radial dot matrix, directional screen-edge horizon aura
(bottom sapphire glow for DockFlip, top glacier-indigo beam for TopSwitch), native-inspired
full-width translucent menu bar header, centered keynote Hero with integrated cinema-wide
interactive macOS display stage (including live Mission Control right-click-to-close),
asymmetric pointer-lit Glass Bento showcases, strict Primary -> Secondary visual hierarchy,
collapsible FAQ accordion, and 100% preserved SEO/GEO technical layer.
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
  --bg0: #06080e;
  --bg1: #0b0f19;
  --bg2: #111726;
  --fg0: #f6f8fc;
  --fg1: rgba(235, 241, 255, 0.70);
  --fg2: rgba(215, 226, 250, 0.48);
  --fg3: rgba(200, 215, 245, 0.34);
  --border: rgba(255, 255, 255, 0.09);
  --border-strong: rgba(255, 255, 255, 0.16);
  --card-bg: rgba(13, 18, 30, 0.66);
  --accent: #2f8eff;
  --accent-bright: #7ec8ff;
  --accent-grad: linear-gradient(112deg, #ffffff 0%, #9ad6ff 52%, #3b9eff 100%);
  --accent-soft: rgba(47, 142, 255, 0.16);
  --accent-glow: rgba(47, 142, 255, 0.32);
  --emerald: #34d399;
  --font-cjk: "PingFang SC", "Hiragino Sans GB", "HarmonyOS Sans SC", "Source Han Sans SC", "Noto Sans CJK SC", "Microsoft YaHei", sans-serif;
  --font-display: "Plus Jakarta Sans", var(--font-cjk), -apple-system, BlinkMacSystemFont, system-ui, sans-serif;
  --font-body: "Inter", var(--font-cjk), -apple-system, BlinkMacSystemFont, system-ui, sans-serif;
  --font-mono: "IBM Plex Mono", ui-monospace, "SF Mono", SFMono-Regular, Menlo, var(--font-cjk), monospace;
}

html[data-app="top-switch"] {
  --accent: #38bdf8;
  --accent-bright: #8eeeff;
  --accent-grad: linear-gradient(112deg, #ffffff 0%, #86ecff 48%, #818cf8 100%);
  --accent-soft: rgba(56, 189, 248, 0.15);
  --accent-glow: rgba(56, 189, 248, 0.28);
}

*, *::before, *::after { box-sizing: border-box; }

html {
  background: var(--bg0);
  color: var(--fg0);
  scroll-behavior: smooth;
  -webkit-text-size-adjust: 100%;
  color-scheme: dark;
}

body {
  margin: 0;
  min-height: 100vh;
  background: var(--bg0);
  color: var(--fg0);
  font-family: var(--font-body);
  font-size: 16px;
  line-height: 1.68;
  letter-spacing: -0.006em;
  overflow-x: hidden;
  -webkit-font-smoothing: antialiased;
  -moz-osx-font-smoothing: grayscale;
  text-rendering: optimizeLegibility;
}

html[lang="zh-Hans"] body {
  font-size: 15.5px;
  line-height: 1.78;
  letter-spacing: 0.01em;
  line-break: strict;
  overflow-wrap: break-word;
}

html[lang="zh-Hans"] h1,
html[lang="zh-Hans"] h2,
html[lang="zh-Hans"] h3 {
  font-feature-settings: "palt" 1;
}

/* Harmonize CJK labels so Chinese UI pills/metadata use clean sans + tabular numbers instead of thin mono fallback */
html[lang="zh-Hans"] .hero-eyebrow-pill,
html[lang="zh-Hans"] .hero-meta,
html[lang="zh-Hans"] .topic-badge,
html[lang="zh-Hans"] .secondary-eyebrow,
html[lang="zh-Hans"] .eyebrow-label,
html[lang="zh-Hans"] .explore-tag,
html[lang="zh-Hans"] .explore-arrow,
html[lang="zh-Hans"] .card-link,
html[lang="zh-Hans"] .stage-spec-chip,
html[lang="zh-Hans"] .chip-row span,
html[lang="zh-Hans"] .companion-copy strong,
html[lang="zh-Hans"] .breadcrumb,
html[lang="zh-Hans"] .meta-row,
html[lang="zh-Hans"] .site-footer {
  font-family: var(--font-body);
  letter-spacing: 0.02em;
  font-variant-numeric: tabular-nums;
}

html[lang="zh-Hans"] .hero-eyebrow-pill,
html[lang="zh-Hans"] .topic-badge {
  font-size: 12px;
  font-weight: 500;
}

html[lang="zh-Hans"] .hero-meta,
html[lang="zh-Hans"] .meta-row,
html[lang="zh-Hans"] .breadcrumb,
html[lang="zh-Hans"] .site-footer {
  font-size: 12.5px;
}

html[lang="zh-Hans"] .secondary-eyebrow,
html[lang="zh-Hans"] .explore-tag,
html[lang="zh-Hans"] .companion-copy strong {
  font-size: 11.5px;
  font-weight: 500;
  letter-spacing: 0.06em;
}

::selection {
  background: rgba(47, 142, 255, 0.30);
  color: #ffffff;
}

/* Original Screen-Edge Atmospheric Canvas: Dot Matrix + Directional Edge Aurora */
.edge-backdrop {
  position: fixed;
  inset: 0;
  z-index: 0;
  pointer-events: none;
  overflow: hidden;
}

.edge-grid {
  position: absolute;
  inset: 0;
  background-image: radial-gradient(rgba(210, 228, 255, 0.13) 1px, transparent 1px);
  background-size: 28px 28px;
  mask-image: radial-gradient(78% 62% at 50% 24%, #000 0%, rgba(0, 0, 0, 0.45) 54%, transparent 100%);
  -webkit-mask-image: radial-gradient(78% 62% at 50% 24%, #000 0%, rgba(0, 0, 0, 0.45) 54%, transparent 100%);
}

/* DockFlip signature: luminous sapphire horizon anchored low (echoing Bottom Dock) */
.edge-aurora {
  position: absolute;
  inset: 0;
  background:
    radial-gradient(66% 42% at 50% 82%, rgba(28, 124, 255, 0.20), transparent 70%),
    radial-gradient(52% 34% at 50% 6%, rgba(80, 165, 255, 0.11), transparent 65%);
}

/* TopSwitch signature: luminous glacier-indigo curtain anchored high (echoing Top Menu Bar) */
html[data-app="top-switch"] .edge-aurora {
  background:
    radial-gradient(74% 38% at 50% -2%, rgba(56, 189, 248, 0.24), rgba(99, 102, 241, 0.08) 52%, transparent 76%),
    radial-gradient(48% 30% at 50% 58%, rgba(56, 189, 248, 0.08), transparent 72%);
}

.site-header, main, .site-footer, .modal-backdrop {
  position: relative;
  z-index: 2;
}

img, svg { max-width: 100%; height: auto; display: block; }
a { color: rgba(242, 246, 255, 0.88); text-decoration: none; transition: color 0.16s ease, opacity 0.16s ease; }
a:hover { color: #ffffff; }
a:focus-visible, button:focus-visible, input:focus-visible, summary:focus-visible {
  outline: 2px solid var(--accent-bright);
  outline-offset: 2px;
}

.skip-link {
  position: fixed;
  left: -9999px;
  top: 12px;
  background: #ffffff;
  color: #06080e;
  padding: 8px 14px;
  border-radius: 999px;
  font-family: var(--font-mono);
  font-size: 12px;
  font-weight: 600;
  z-index: 200;
}
.skip-link:focus { left: 16px; }

.container {
  width: 100%;
  max-width: 1120px;
  margin: 0 auto;
  padding: 0 28px;
}

.container-guide {
  max-width: 960px;
}

.container-reading {
  max-width: 840px;
}

.container-narrow {
  max-width: 780px;
}

/* Progressive scroll-reveal choreography (always visible without JS) */
.js-reveal [data-reveal] {
  opacity: 0;
  transform: translateY(18px);
  transition: opacity 0.68s cubic-bezier(0.22, 1, 0.36, 1), transform 0.68s cubic-bezier(0.22, 1, 0.36, 1);
}
.js-reveal [data-reveal].is-visible {
  opacity: 1;
  transform: translateY(0);
}

/* ==========================================================================
   NATIVE-INSPIRED FULL-WIDTH TRANSLUCENT MACOS MENU BAR HEADER
   ========================================================================== */
.site-header {
  position: sticky;
  top: 0;
  z-index: 60;
  background: rgba(6, 8, 14, 0.72);
  backdrop-filter: blur(24px) saturate(180%);
  -webkit-backdrop-filter: blur(24px) saturate(180%);
  border-bottom: 1px solid rgba(255, 255, 255, 0.075);
}

.nav-bar {
  max-width: 1160px;
  margin: 0 auto;
  height: 58px;
  padding: 0 28px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
}

.brand {
  display: inline-flex;
  align-items: center;
  gap: 10px;
  color: #ffffff;
  font-family: var(--font-display);
  font-size: 16px;
  font-weight: 600;
  letter-spacing: -0.02em;
}
.brand img {
  width: 26px;
  height: 26px;
  border-radius: 7px;
  box-shadow: 0 4px 14px rgba(0, 110, 255, 0.32);
}

.site-nav {
  display: flex;
  align-items: center;
  gap: 6px;
}

.nav-link {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  height: 32px;
  padding: 0 12px;
  border-radius: 8px;
  color: rgba(235, 241, 255, 0.66);
  font-size: 13.5px;
  font-weight: 500;
  transition: color 0.16s ease, background-color 0.16s ease;
}
.nav-link:hover,
.nav-link[aria-current="page"] {
  color: #ffffff;
  background: rgba(255, 255, 255, 0.065);
}

.nav-sep {
  width: 1px;
  height: 16px;
  background: rgba(255, 255, 255, 0.10);
  margin: 0 4px;
}

.nav-icon-btn {
  width: 32px;
  padding: 0;
}

.nav-dl {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  height: 32px;
  padding: 0 14px;
  margin-left: 4px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.10);
  border: 1px solid rgba(255, 255, 255, 0.14);
  color: #ffffff;
  font-size: 13px;
  font-weight: 500;
  transition: background-color 0.16s ease, border-color 0.16s ease;
}
.nav-dl:hover {
  background: rgba(255, 255, 255, 0.18);
  border-color: rgba(255, 255, 255, 0.28);
}

/* ==========================================================================
   PRIMARY STAGE 1: CENTERED KEYNOTE HERO + INTEGRATED MACOS DISPLAY STAGE
   ========================================================================== */
.hero {
  padding: 64px 0 88px;
  text-align: center;
}

.hero-subpage {
  padding: 68px 0 44px;
}

.hero-icon-wrap {
  position: relative;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  margin-bottom: 20px;
}
.hero-icon-wrap::before {
  content: "";
  position: absolute;
  inset: -14px;
  border-radius: 28px;
  background: radial-gradient(circle, var(--accent-glow), transparent 72%);
  filter: blur(16px);
  pointer-events: none;
}
.hero-app-icon {
  position: relative;
  width: 56px;
  height: 56px;
  border-radius: 14px;
  box-shadow: 0 14px 36px -8px rgba(0, 100, 255, 0.50), 0 0 0 1px rgba(255, 255, 255, 0.18);
}

.hero-eyebrow-pill {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  margin: 0 auto 20px;
  padding: 5px 14px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.045);
  border: 1px solid rgba(255, 255, 255, 0.10);
  font-family: var(--font-mono);
  font-size: 11.5px;
  color: rgba(235, 243, 255, 0.76);
  letter-spacing: 0.02em;
}

.hero-title {
  margin: 0 auto;
  font-family: var(--font-display);
  font-size: clamp(2.65rem, 5.2vw, 68px);
  font-weight: 600;
  line-height: 1.08;
  letter-spacing: -0.038em;
  color: #ffffff;
  max-width: 980px;
  text-wrap: balance;
}

html[lang="zh-Hans"] .hero-title {
  font-size: clamp(2.5rem, 5.2vw, 68px);
  line-height: 1.15;
  letter-spacing: -0.025em;
}

.hero-accent {
  background: var(--accent-grad);
  -webkit-background-clip: text;
  background-clip: text;
  -webkit-text-fill-color: transparent;
}

.hero-subpage h1 {
  margin: 0 0 16px;
  font-family: var(--font-display);
  font-size: clamp(2.0rem, 4.2vw, 50px);
  font-weight: 600;
  line-height: 1.1;
  letter-spacing: -0.03em;
  color: #ffffff;
  max-width: 860px;
  text-wrap: balance;
}

.hero-lead {
  margin: 22px auto 0;
  max-width: 580px;
  font-size: clamp(16.5px, 1.55vw, 18.5px);
  font-weight: 400;
  line-height: 1.66;
  color: var(--fg1);
  text-wrap: pretty;
}
.hero-subpage .hero-lead {
  margin-left: 0;
  margin-right: 0;
  max-width: 680px;
}
.hero-lead strong { color: #ffffff; font-weight: 500; }

.cta-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: center;
  gap: 12px;
  margin-top: 30px;
}
.hero-subpage .cta-row,
.section .cta-row { justify-content: flex-start; }

/* Apple-inspired full-pill buttons (completely distinct from Mos rectangles) */
.btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 9px;
  height: 48px;
  padding: 0 24px;
  border-radius: 999px;
  font-family: var(--font-body);
  font-size: 14.5px;
  font-weight: 600;
  letter-spacing: -0.005em;
  cursor: pointer;
  border: 1px solid transparent;
  transition: transform 0.18s cubic-bezier(0.22, 1, 0.36, 1), background-color 0.18s ease, border-color 0.18s ease, box-shadow 0.22s ease, color 0.16s ease;
}
.btn:hover { transform: translateY(-1.5px); }

.btn-primary {
  background: #ffffff;
  color: #06080e;
  box-shadow:
    0 1px 0 rgba(255, 255, 255, 1) inset,
    0 14px 38px -8px var(--accent-glow),
    0 14px 32px -12px rgba(0, 0, 0, 0.85);
}
.btn-primary:hover {
  color: #000000;
  background: #f4f8ff;
  box-shadow:
    0 1px 0 rgba(255, 255, 255, 1) inset,
    0 18px 46px -6px rgba(60, 160, 255, 0.45),
    0 18px 40px -12px rgba(0, 0, 0, 0.90);
}

.btn-secondary {
  background: rgba(255, 255, 255, 0.06);
  border-color: rgba(255, 255, 255, 0.13);
  color: rgba(245, 248, 255, 0.90);
  backdrop-filter: blur(14px);
}
.btn-secondary:hover {
  background: rgba(255, 255, 255, 0.11);
  border-color: rgba(255, 255, 255, 0.25);
  color: #ffffff;
}

.btn-ghost-link {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  height: 48px;
  padding: 0 12px;
  color: var(--fg2);
  font-size: 14px;
  font-weight: 500;
  border-radius: 999px;
}
.btn-ghost-link:hover {
  color: #ffffff;
  background: rgba(255, 255, 255, 0.05);
}

.hero-meta {
  margin: 16px 0 0;
  font-family: var(--font-mono);
  font-size: 12px;
  font-variant-numeric: tabular-nums;
  color: var(--fg2);
  letter-spacing: 0.015em;
}

/* ==========================================================================
   INTEGRATED CINEMA-WIDE INTERACTIVE MACOS DISPLAY STAGE
   ========================================================================== */
.stage-outer {
  position: relative;
  max-width: 960px;
  margin: 46px auto 0;
  text-align: left;
}

.stage-glow {
  position: absolute;
  inset: -20px 36px -34px;
  border-radius: 40px;
  background: radial-gradient(64% 58% at 50% 85%, var(--accent-glow), transparent 72%);
  filter: blur(42px);
  pointer-events: none;
  z-index: 0;
}
html[data-app="top-switch"] .stage-glow {
  background: radial-gradient(68% 54% at 50% 10%, var(--accent-glow), transparent 72%);
}

/* Native macOS Segmented Mode Switcher above the Display */
.stage-tabs {
  position: relative;
  z-index: 2;
  display: inline-flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 4px;
  padding: 4px;
  margin: 0 auto 16px;
  border-radius: 999px;
  background: rgba(14, 19, 32, 0.86);
  border: 1px solid rgba(255, 255, 255, 0.10);
  backdrop-filter: blur(18px);
}
.stage-tabs-wrap {
  display: flex;
  justify-content: center;
}

.stage-tab {
  height: 34px;
  padding: 0 15px;
  border-radius: 999px;
  border: 0;
  background: transparent;
  color: var(--fg1);
  font-family: var(--font-body);
  font-size: 13px;
  font-weight: 500;
  cursor: pointer;
  transition: background-color 0.18s ease, color 0.18s ease, box-shadow 0.18s ease;
}
.stage-tab:hover { color: #ffffff; }
.stage-tab.is-active {
  background: rgba(255, 255, 255, 0.14);
  color: #ffffff;
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.18), 0 4px 14px rgba(0, 0, 0, 0.35);
}

/* Photorealistic Dark macOS Display Viewport */
.mac-display {
  position: relative;
  z-index: 1;
  border-radius: 22px;
  overflow: hidden;
  background: #0a0e18;
  border: 1px solid rgba(255, 255, 255, 0.14);
  box-shadow:
    0 1px 0 rgba(255, 255, 255, 0.18) inset,
    0 40px 100px -24px rgba(0, 0, 0, 0.92);
}

/* Authentic macOS Top Menu Bar inside Stage */
.mac-menubar {
  position: relative;
  display: flex;
  align-items: center;
  justify-content: space-between;
  height: 34px;
  padding: 0 16px;
  background: rgba(12, 16, 28, 0.82);
  backdrop-filter: blur(20px);
  border-bottom: 1px solid rgba(255, 255, 255, 0.08);
  font-size: 12px;
  font-weight: 500;
  color: rgba(255, 255, 255, 0.86);
  user-select: none;
  transition: background-color 0.18s ease, border-color 0.18s ease, box-shadow 0.18s ease;
}
.mac-menubar-left {
  display: inline-flex;
  align-items: center;
  gap: 14px;
}
.mac-menubar-left span:not(:first-child) {
  color: rgba(255, 255, 255, 0.52);
  font-weight: 400;
}
.mac-menubar-right {
  display: inline-flex;
  align-items: center;
  gap: 12px;
  font-family: var(--font-mono);
  font-size: 11px;
  color: rgba(255, 255, 255, 0.68);
}

.mac-menubar-live {
  cursor: ns-resize;
  background: linear-gradient(90deg, rgba(56, 189, 248, 0.16), rgba(99, 102, 241, 0.14), rgba(56, 189, 248, 0.16));
  border-bottom-color: rgba(126, 218, 255, 0.44);
  box-shadow: 0 4px 28px -4px rgba(56, 189, 248, 0.32);
}
.mac-menubar-live:hover {
  background: linear-gradient(90deg, rgba(56, 189, 248, 0.24), rgba(99, 102, 241, 0.22), rgba(56, 189, 248, 0.24));
  border-bottom-color: rgba(160, 232, 255, 0.72);
}
.menubar-cue-pill {
  padding: 2px 10px;
  border-radius: 999px;
  background: rgba(56, 189, 248, 0.20);
  border: 1px solid rgba(142, 238, 255, 0.45);
  color: #ffffff;
  font-size: 11px;
  font-weight: 500;
}

/* Rich macOS Abstract Sequoia Dark Wallpaper Canvas */
.mac-screen {
  position: relative;
  height: 356px;
  padding: 22px 26px 16px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  overflow: hidden;
  background:
    radial-gradient(62% 72% at 18% 22%, rgba(36, 108, 255, 0.30), transparent 64%),
    radial-gradient(58% 68% at 84% 72%, rgba(18, 168, 198, 0.22), transparent 64%),
    radial-gradient(50% 56% at 52% 96%, rgba(92, 64, 210, 0.20), transparent 66%),
    linear-gradient(160deg, #0b1122 0%, #070b15 58%, #0a1020 100%);
}

/* DockFlip Desktop Layer */
.df-workspace {
  position: relative;
  flex: 1;
  width: 100%;
  max-width: 720px;
  margin: 0 auto;
}

.mac-win {
  position: absolute;
  border-radius: 13px;
  background: linear-gradient(180deg, rgba(30, 36, 52, 0.90), rgba(18, 22, 34, 0.94));
  backdrop-filter: blur(22px);
  border: 1px solid rgba(255, 255, 255, 0.16);
  box-shadow: 0 22px 48px rgba(0, 0, 0, 0.56), inset 0 1px 0 rgba(255, 255, 255, 0.12);
  padding: 12px 15px;
  transition: transform 0.38s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.28s ease;
}
.mac-win.w-back { left: 20px; top: 8px; width: 54%; height: 158px; z-index: 2; }
.mac-win.w-front { right: 20px; top: 34px; width: 56%; height: 164px; z-index: 3; }
.mac-win.w-manual {
  left: 50%;
  transform: translateX(-50%);
  bottom: 10px;
  width: min(440px, 92%);
  height: 36px;
  z-index: 1;
  background: rgba(12, 18, 30, 0.78);
  border: 1px dashed rgba(52, 211, 153, 0.42);
  box-shadow: none;
  display: none;
  align-items: center;
  justify-content: space-between;
  padding: 0 14px;
}
.mac-win.w-manual.is-shown { display: flex; }

.mac-win.is-hidden {
  opacity: 0;
  transform: scale(0.92);
  pointer-events: none;
}
.mac-win.is-minimized {
  opacity: 0;
  transform: translateY(120px) scale(0.22);
  pointer-events: none;
}
.mac-win.is-shaking {
  animation: microShake 0.28s ease;
}
@keyframes microShake {
  0%, 100% { transform: translateX(0); }
  25% { transform: translateX(-5px); }
  75% { transform: translateX(5px); }
}

.win-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin-bottom: 14px;
}
.win-lights {
  display: flex;
  gap: 6px;
}
.win-lights span { width: 9px; height: 9px; border-radius: 50%; }
.win-lights span:nth-child(1) { background: #ff5f57; }
.win-lights span:nth-child(2) { background: #febc2e; }
.win-lights span:nth-child(3) { background: #28c840; }

.win-title {
  font-family: var(--font-mono);
  font-size: 11px;
  color: rgba(255, 255, 255, 0.68);
}
.win-lines {
  display: grid;
  gap: 8px;
}
.win-line {
  height: 7px;
  border-radius: 99px;
  background: rgba(255, 255, 255, 0.11);
}
.win-line.w70 { width: 72%; }
.win-line.w45 { width: 46%; opacity: 0.65; }
.win-pill-ok {
  font-family: var(--font-mono);
  font-size: 10.5px;
  color: var(--emerald);
}

/* Mission Control Interactive Mode Layer (DockFlip exclusive killer demo) */
.mc-layer {
  position: absolute;
  inset: 0;
  display: none;
  flex-direction: column;
  justify-content: center;
  gap: 16px;
  padding: 18px 28px 26px;
  background: rgba(7, 10, 20, 0.72);
  backdrop-filter: blur(18px);
  z-index: 6;
}
.mc-layer.is-open { display: flex; }
.mc-spaces-bar {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 10px;
}
.mc-space-thumb {
  padding: 5px 14px;
  border-radius: 8px;
  background: rgba(255, 255, 255, 0.08);
  border: 1px solid rgba(255, 255, 255, 0.12);
  font-family: var(--font-mono);
  font-size: 11px;
  color: rgba(255, 255, 255, 0.72);
}
.mc-space-thumb.is-cur {
  border-color: var(--accent-bright);
  color: #ffffff;
  background: rgba(47, 142, 255, 0.18);
}

.mc-grid {
  display: flex;
  justify-content: center;
  align-items: stretch;
  max-width: 800px;
  width: 100%;
  margin: 0 auto;
}
.mc-card {
  position: relative;
  flex: 1 1 0;
  max-width: 248px;
  height: 152px;
  margin: 0 8px;
  border-radius: 13px;
  background: linear-gradient(180deg, rgba(34, 42, 62, 0.92), rgba(18, 23, 36, 0.96));
  border: 1px solid rgba(255, 255, 255, 0.15);
  padding: 12px 14px;
  cursor: context-menu;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  transition: transform 0.24s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.22s ease, max-width 0.26s ease, margin 0.26s ease, padding 0.26s ease, border-color 0.18s ease, box-shadow 0.18s ease;
}
.mc-card:hover {
  transform: translateY(-4px) scale(1.02);
  border-color: rgba(255, 95, 87, 0.65);
  box-shadow: 0 18px 40px -12px rgba(255, 95, 87, 0.26);
}
.mc-card.is-closed {
  flex: 0 0 0;
  max-width: 0;
  margin: 0;
  padding: 0;
  border-width: 0;
  opacity: 0;
  transform: scale(0.76);
  overflow: hidden;
  pointer-events: none;
}
.mc-close-hint {
  font-family: var(--font-mono);
  font-size: 10.5px;
  color: rgba(255, 130, 124, 0.92);
  opacity: 0.85;
}
.mc-reset-btn {
  align-self: center;
  padding: 6px 14px;
  border-radius: 999px;
  border: 1px solid rgba(255, 255, 255, 0.18);
  background: rgba(255, 255, 255, 0.08);
  color: #ffffff;
  font-size: 12px;
  font-weight: 500;
  cursor: pointer;
}
.mc-reset-btn:hover { background: rgba(255, 255, 255, 0.16); }

/* Authentic Frosted Glass macOS Dock */
.mac-dock-wrap {
  display: flex;
  justify-content: center;
  padding-top: 8px;
}
.mac-dock {
  display: inline-flex;
  align-items: center;
  gap: 11px;
  padding: 8px 16px;
  border-radius: 18px;
  background: rgba(255, 255, 255, 0.10);
  backdrop-filter: blur(22px);
  border: 1px solid rgba(255, 255, 255, 0.18);
  box-shadow: 0 16px 36px rgba(0, 0, 0, 0.55), inset 0 1px 0 rgba(255, 255, 255, 0.18);
}

.dock-app {
  position: relative;
  width: 44px;
  height: 44px;
  border-radius: 11px;
  border: 1px solid rgba(255, 255, 255, 0.20);
  color: #ffffff;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  cursor: default;
  transition: transform 0.18s cubic-bezier(0.22, 1, 0.36, 1), box-shadow 0.18s ease;
}
.dock-ico-finder { background: linear-gradient(180deg, #52b8ff 0%, #1c6eff 100%); }
.dock-ico-notes { background: linear-gradient(180deg, #ffd166 0%, #f59e0b 100%); color: #1c1406; }
.dock-ico-mail { background: linear-gradient(180deg, #38bdf8 0%, #2563eb 100%); }
.dock-ico-term { background: linear-gradient(180deg, #334155 0%, #0f172a 100%); }
.dock-app.is-active-app {
  cursor: pointer;
  background: linear-gradient(180deg, #4cd7ff 0%, #0066ff 100%);
  border-color: rgba(255, 255, 255, 0.72);
  box-shadow: 0 8px 24px rgba(0, 128, 255, 0.55), inset 0 1px 0 rgba(255, 255, 255, 0.6);
}
.dock-app.is-active-app:hover {
  transform: translateY(-5px) scale(1.08);
  box-shadow: 0 14px 32px rgba(0, 150, 255, 0.72), inset 0 1px 0 rgba(255, 255, 255, 0.72);
}
.dock-app.is-active-app::after {
  content: "";
  position: absolute;
  bottom: -6px;
  width: 4.5px;
  height: 4.5px;
  border-radius: 50%;
  background: #ffffff;
}
.dock-app.is-active-app.is-pulsing::before {
  content: "";
  position: absolute;
  inset: -6px;
  border-radius: 15px;
  border: 1.5px solid rgba(142, 216, 255, 0.80);
  animation: dockRing 2.1s cubic-bezier(0.22, 1, 0.36, 1) infinite;
}
@keyframes dockRing {
  0% { opacity: 0.9; transform: scale(0.95); }
  75% { opacity: 0; transform: scale(1.25); }
  100% { opacity: 0; transform: scale(1.25); }
}

/* TopSwitch Full-Width Spaces & HUD Stage */
.ts-viewport {
  position: relative;
  flex: 1;
  width: 100%;
  overflow: hidden;
  border-radius: 14px;
}
.space-track {
  display: flex;
  width: 300%;
  height: 100%;
  transition: transform 0.42s cubic-bezier(0.22, 1, 0.36, 1);
}
.space-slide {
  width: 33.3333%;
  height: 100%;
  padding: 6px;
  display: flex;
  align-items: center;
  justify-content: center;
}
.space-desktop-card {
  width: 100%;
  max-width: 680px;
  height: 236px;
  border-radius: 16px;
  border: 1px solid rgba(255, 255, 255, 0.14);
  padding: 18px 20px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  box-shadow: 0 24px 56px rgba(0, 0, 0, 0.50), inset 0 1px 0 rgba(255, 255, 255, 0.12);
}
.space-d1 { background: radial-gradient(85% 90% at 18% 15%, rgba(56, 189, 248, 0.28), transparent 64%), rgba(16, 22, 38, 0.92); }
.space-d2 { background: radial-gradient(85% 90% at 80% 15%, rgba(52, 211, 153, 0.24), transparent 64%), rgba(14, 24, 32, 0.92); }
.space-d3 { background: radial-gradient(85% 90% at 50% 12%, rgba(129, 140, 248, 0.28), transparent 64%), rgba(20, 18, 38, 0.92); }

.space-label-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
}
.space-badge {
  padding: 3px 10px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.10);
  font-family: var(--font-mono);
  font-size: 11px;
  color: rgba(255, 255, 255, 0.88);
}

.cmdtab-overlay {
  position: absolute;
  inset: 0;
  display: none;
  align-items: center;
  justify-content: center;
  background: rgba(7, 10, 18, 0.55);
  backdrop-filter: blur(8px);
  z-index: 6;
}
.cmdtab-overlay.is-open { display: flex; }
.cmdtab-box {
  padding: 20px 26px;
  border-radius: 22px;
  background: rgba(22, 28, 44, 0.90);
  backdrop-filter: blur(28px);
  border: 1px solid rgba(255, 255, 255, 0.20);
  box-shadow: 0 28px 70px rgba(0, 0, 0, 0.72);
  text-align: center;
}
.cmdtab-row {
  display: flex;
  gap: 14px;
  margin-top: 12px;
}
.cmdtab-app {
  width: 58px;
  height: 58px;
  border-radius: 14px;
  border: 1px solid rgba(255, 255, 255, 0.12);
  background: rgba(255, 255, 255, 0.06);
  color: rgba(255, 255, 255, 0.78);
  font-family: var(--font-mono);
  font-size: 12px;
  font-weight: 500;
  display: flex;
  align-items: center;
  justify-content: center;
  transition: transform 0.16s ease, background-color 0.16s ease, box-shadow 0.16s ease;
}
.cmdtab-app.selected {
  background: linear-gradient(180deg, #4cd7ff 0%, #2563eb 100%);
  color: #ffffff;
  border-color: rgba(255, 255, 255, 0.80);
  font-weight: 700;
  transform: scale(1.10);
  box-shadow: 0 10px 28px rgba(37, 99, 235, 0.55);
}

.guard-overlay {
  position: absolute;
  inset: 0;
  display: none;
  align-items: center;
  justify-content: center;
  padding: 16px;
  z-index: 6;
}
.guard-overlay.is-open { display: flex; }
.guard-win {
  width: 100%;
  max-width: 620px;
  height: 248px;
  border-radius: 15px;
  background: rgba(18, 22, 34, 0.95);
  border: 1px solid rgba(255, 255, 255, 0.16);
  box-shadow: 0 24px 60px rgba(0, 0, 0, 0.65);
  padding: 14px 18px;
  display: flex;
  flex-direction: column;
}
.scroll-feed {
  flex: 1;
  overflow-y: auto;
  padding-right: 6px;
  mask-image: linear-gradient(to bottom, transparent, #000 12%, #000 88%, transparent);
  -webkit-mask-image: linear-gradient(to bottom, transparent, #000 12%, #000 88%, transparent);
}
.scroll-row {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 8px 4px;
  border-bottom: 1px solid rgba(255, 255, 255, 0.06);
  font-family: var(--font-mono);
  font-size: 11px;
  color: var(--fg2);
}
.scroll-row-bar {
  flex: 1;
  height: 6px;
  border-radius: 99px;
  background: rgba(255, 255, 255, 0.10);
}

.mini-spaces-dots {
  display: inline-flex;
  align-items: center;
  gap: 5px;
}
.space-pip {
  width: 14px;
  height: 4.5px;
  border-radius: 99px;
  background: rgba(255, 255, 255, 0.24);
  transition: width 0.2s ease, background-color 0.2s ease;
}
.space-pip.active {
  width: 26px;
  background: #ffffff;
}

/* Stage Bottom Feedback Bar */
.stage-status-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  padding: 13px 20px;
  background: rgba(9, 12, 21, 0.94);
  border-top: 1px solid rgba(255, 255, 255, 0.08);
}
.stage-status-msg {
  display: inline-flex;
  align-items: center;
  gap: 9px;
  font-size: 13px;
  color: rgba(240, 245, 255, 0.86);
}
.live-dot {
  width: 7px;
  height: 7px;
  border-radius: 50%;
  background: var(--accent-bright);
  box-shadow: 0 0 10px var(--accent);
  flex-shrink: 0;
}
.stage-controls {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}
.step-btn {
  height: 28px;
  padding: 0 11px;
  border-radius: 999px;
  border: 1px solid rgba(255, 255, 255, 0.14);
  background: rgba(255, 255, 255, 0.06);
  color: rgba(255, 255, 255, 0.88);
  font-family: var(--font-mono);
  font-size: 11.5px;
  cursor: pointer;
  transition: background-color 0.15s ease, border-color 0.15s ease;
}
.step-btn:hover {
  background: rgba(255, 255, 255, 0.14);
  border-color: rgba(255, 255, 255, 0.28);
}
.stage-spec-chip {
  font-family: var(--font-mono);
  font-size: 11px;
  color: var(--fg2);
  padding: 4px 10px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.04);
  border: 1px solid rgba(255, 255, 255, 0.08);
}

/* ==========================================================================
   PRIMARY STAGE 2: ORIGINAL ASYMMETRIC GLASS BENTO SHOWCASE
   Pointer-tracking specular sheen + macOS Wallpaper Presentation Stages
   ========================================================================== */
.section {
  padding: 72px 0;
}
.section-bento {
  padding: 96px 0 88px;
}
.section-secondary {
  padding: 54px 0;
}

.section-intro {
  text-align: center;
  max-width: 640px;
  margin: 0 auto 48px;
}

.topic-badge {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  padding: 5px 12px;
  border-radius: 999px;
  background: var(--accent-soft);
  border: 1px solid rgba(126, 200, 255, 0.24);
  color: var(--accent-bright);
  font-family: var(--font-mono);
  font-size: 11px;
  font-weight: 500;
  letter-spacing: 0.04em;
  margin-bottom: 16px;
}

h2 {
  margin: 0 0 14px;
  font-family: var(--font-display);
  font-size: clamp(2.0rem, 4.0vw, 46px);
  font-weight: 600;
  line-height: 1.1;
  letter-spacing: -0.032em;
  color: #ffffff;
  text-wrap: balance;
}

html[lang="zh-Hans"] h2 {
  font-size: clamp(1.8rem, 3.4vw, 42px);
  line-height: 1.22;
  letter-spacing: -0.02em;
}

.section-lead {
  margin: 0;
  font-size: 16px;
  line-height: 1.7;
  color: var(--fg1);
  text-wrap: pretty;
}

.bento-grid {
  display: grid;
  grid-template-columns: repeat(12, minmax(0, 1fr));
  gap: 20px;
}

.bento-card {
  position: relative;
  border-radius: 24px;
  background: var(--card-bg);
  border: 1px solid var(--border);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.08), 0 24px 64px -30px rgba(0, 0, 0, 0.85);
  overflow: hidden;
  transition: border-color 0.24s ease;
}
.bento-card::before {
  content: "";
  position: absolute;
  inset: 0;
  background: radial-gradient(480px circle at var(--mx, 50%) var(--my, 0%), rgba(126, 200, 255, 0.09), transparent 55%);
  opacity: 0;
  transition: opacity 0.3s ease;
  pointer-events: none;
}
.bento-card:hover { border-color: var(--border-strong); }
.bento-card:hover::before { opacity: 1; }

/* Row 1: Wide Flagship Bento Card */
.bento-wide {
  grid-column: span 12;
  display: grid;
  grid-template-columns: 5fr 7fr;
  gap: 32px;
  align-items: center;
  padding: 36px;
}

.bento-copy h3 {
  margin: 0 0 12px;
  font-family: var(--font-display);
  font-size: clamp(1.5rem, 2.4vw, 28px);
  font-weight: 600;
  line-height: 1.18;
  letter-spacing: -0.025em;
  color: #ffffff;
  text-wrap: balance;
}
.bento-copy p {
  margin: 0;
  font-size: 15.5px;
  line-height: 1.68;
  color: var(--fg1);
}

.chip-list {
  display: flex;
  flex-direction: column;
  gap: 8px;
  margin-top: 22px;
}
.chip-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  padding: 9px 13px;
  border-radius: 12px;
  background: rgba(255, 255, 255, 0.035);
  border: 1px solid rgba(255, 255, 255, 0.07);
  font-size: 13px;
}
.chip-row strong {
  color: #ffffff;
  font-weight: 500;
}
.chip-row span {
  font-family: var(--font-mono);
  font-size: 12px;
  color: var(--accent-bright);
  text-align: right;
}

/* macOS Aurora Wallpaper Stage for real dark Retina screenshots */
.wallpaper-stage {
  position: relative;
  padding: 20px;
  border-radius: 18px;
  background:
    radial-gradient(85% 75% at 15% 10%, rgba(47, 142, 255, 0.24), transparent 62%),
    radial-gradient(75% 75% at 90% 90%, rgba(99, 102, 241, 0.20), transparent 62%),
    linear-gradient(155deg, #0f162a 0%, #090d1a 100%);
  border: 1px solid rgba(255, 255, 255, 0.10);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.12);
}
.wallpaper-stage img {
  width: 100%;
  border-radius: 12px;
  box-shadow: 0 24px 56px -14px rgba(0, 0, 0, 0.85), 0 0 0 1px rgba(255, 255, 255, 0.10);
}

/* Row 2: Asymmetric Visual Bento + Dual Metric/Highlight Stack */
.bento-visual {
  grid-column: span 7;
  padding: 30px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  gap: 24px;
}
.bento-stack {
  grid-column: span 5;
  display: grid;
  grid-template-rows: 1fr 1fr;
  gap: 20px;
}
.bento-tile {
  padding: 28px 30px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  gap: 14px;
}
.bento-stat {
  font-family: var(--font-display);
  font-size: clamp(2.1rem, 3.4vw, 40px);
  font-weight: 700;
  line-height: 1.08;
  letter-spacing: -0.035em;
  font-variant-numeric: tabular-nums;
  background: var(--accent-grad);
  -webkit-background-clip: text;
  background-clip: text;
  -webkit-text-fill-color: transparent;
}
.bento-tile h3 {
  margin: 0 0 6px;
  font-family: var(--font-display);
  font-size: 19px;
  font-weight: 600;
  color: #ffffff;
  letter-spacing: -0.02em;
}
.bento-tile p {
  margin: 0;
  font-size: 14.5px;
  line-height: 1.65;
  color: var(--fg1);
}
.bento-icon-pill {
  width: 40px;
  height: 40px;
  border-radius: 12px;
  background: var(--accent-soft);
  border: 1px solid rgba(126, 200, 255, 0.22);
  color: var(--accent-bright);
  display: inline-flex;
  align-items: center;
  justify-content: center;
}

/* ==========================================================================
   SECONDARY ZONE: QUIET TRUST STRIP, COLLAPSIBLE FAQ, EXPLORE DOCK
   ========================================================================== */
.divider-wrap {
  max-width: 1120px;
  margin: 8px auto;
  padding: 0 28px;
}
.divider-line {
  width: 100%;
  height: 1px;
  background: linear-gradient(90deg, transparent 0%, rgba(255, 255, 255, 0.12) 50%, transparent 100%);
}

.secondary-eyebrow {
  font-family: var(--font-mono);
  font-size: 10.5px;
  letter-spacing: 0.20em;
  text-transform: uppercase;
  color: var(--fg3);
  margin: 0 0 8px;
}
.secondary-h2 {
  margin: 0 0 22px;
  font-family: var(--font-display);
  font-size: clamp(1.3rem, 2.1vw, 22px);
  font-weight: 600;
  line-height: 1.28;
  letter-spacing: -0.02em;
  color: rgba(242, 246, 255, 0.88);
}

.trust-strip {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 1px;
  border-radius: 18px;
  overflow: hidden;
  border: 1px solid var(--border);
  background: rgba(255, 255, 255, 0.06);
}
.trust-cell {
  background: rgba(10, 14, 24, 0.90);
  padding: 20px 22px;
}
.trust-title {
  font-family: var(--font-display);
  font-size: 14px;
  font-weight: 600;
  color: rgba(248, 250, 255, 0.92);
  margin: 0 0 4px;
}
.trust-desc {
  margin: 0;
  font-size: 12.5px;
  color: var(--fg2);
  line-height: 1.5;
}

.faq-accordion {
  border-top: 1px solid rgba(255, 255, 255, 0.08);
}
.faq-acc-item {
  border-bottom: 1px solid rgba(255, 255, 255, 0.075);
}
.faq-acc-item summary {
  list-style: none;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 18px;
  padding: 17px 2px;
  cursor: pointer;
  font-size: 15px;
  font-weight: 500;
  color: rgba(240, 246, 255, 0.86);
  transition: color 0.16s ease;
}
.faq-acc-item summary::-webkit-details-marker { display: none; }
.faq-acc-item summary:hover { color: #ffffff; }
.faq-acc-item summary::after {
  content: "+";
  flex-shrink: 0;
  font-family: var(--font-mono);
  font-size: 17px;
  color: var(--fg2);
  transition: transform 0.2s ease, color 0.16s ease;
}
.faq-acc-item[open] summary { color: #ffffff; }
.faq-acc-item[open] summary::after {
  transform: rotate(45deg);
  color: var(--accent-bright);
}
.faq-acc-body {
  padding: 0 2px 18px;
  font-size: 14.5px;
  line-height: 1.7;
  color: var(--fg1);
  max-width: 72ch;
}
.faq-acc-body p { margin: 0; }
.faq-acc-body p + p { margin-top: 8px; }

.explore-grid {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 12px;
}
.explore-tile {
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  gap: 10px;
  padding: 18px;
  border-radius: 16px;
  background: rgba(11, 15, 25, 0.72);
  border: 1px solid rgba(255, 255, 255, 0.075);
  transition: border-color 0.18s ease, background-color 0.18s ease, transform 0.18s ease;
}
.explore-tile:hover {
  border-color: rgba(126, 200, 255, 0.28);
  background: rgba(16, 22, 36, 0.88);
  transform: translateY(-2px);
}
.explore-tag {
  font-family: var(--font-mono);
  font-size: 10px;
  letter-spacing: 0.16em;
  text-transform: uppercase;
  color: var(--fg3);
}
.explore-tile h3 {
  margin: 6px 0 4px;
  font-size: 14.5px;
  font-weight: 600;
  line-height: 1.38;
  color: rgba(246, 249, 255, 0.92);
  text-wrap: balance;
}
.explore-tile p {
  margin: 0;
  font-size: 12.5px;
  line-height: 1.55;
  color: var(--fg2);
}
.explore-arrow {
  font-family: var(--font-mono);
  font-size: 11.5px;
  color: rgba(255, 255, 255, 0.52);
}
.explore-tile:hover .explore-arrow { color: var(--accent-bright); }

.companion-strip {
  margin-top: 14px;
  padding: 18px 22px;
  border-radius: 16px;
  background: rgba(11, 15, 25, 0.74);
  border: 1px solid rgba(255, 255, 255, 0.08);
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 16px 24px;
}
.companion-left {
  display: flex;
  align-items: center;
  gap: 16px;
}
.companion-badge-art {
  flex-shrink: 0;
  width: 42px;
  height: 42px;
  border-radius: 12px;
  background: linear-gradient(180deg, rgba(56, 189, 248, 0.18), rgba(37, 99, 235, 0.16));
  border: 1px solid rgba(126, 200, 255, 0.28);
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  padding: 7px 6px;
}
.companion-badge-art span { display: block; height: 4px; border-radius: 99px; }
.companion-badge-art span:first-child { background: var(--accent-bright); width: 100%; }
.companion-badge-art span:last-child { background: rgba(255, 255, 255, 0.50); width: 72%; margin: 0 auto; }

.companion-copy strong {
  display: block;
  font-family: var(--font-mono);
  font-size: 10px;
  letter-spacing: 0.18em;
  text-transform: uppercase;
  color: var(--fg3);
  margin-bottom: 3px;
}
.companion-copy p {
  margin: 0;
  font-size: 14px;
  color: var(--fg1);
}
.companion-pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  height: 36px;
  padding: 0 16px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.06);
  border: 1px solid rgba(255, 255, 255, 0.12);
  font-size: 13px;
  font-weight: 500;
  color: rgba(248, 250, 255, 0.90);
  white-space: nowrap;
}
.companion-pill:hover {
  background: rgba(255, 255, 255, 0.12);
  border-color: rgba(255, 255, 255, 0.24);
  color: #ffffff;
}

/* ==========================================================================
   FINALE: ORIGINAL FROSTED OBSIDIAN MONOLITH CLOSING CARD
   ========================================================================== */
.closing-section {
  padding: 54px 0 96px;
}
.closing-monolith {
  position: relative;
  max-width: 860px;
  margin: 0 auto;
  padding: 58px 36px;
  border-radius: 28px;
  text-align: center;
  background:
    radial-gradient(75% 80% at 50% 0%, var(--accent-soft), transparent 68%),
    linear-gradient(180deg, rgba(16, 22, 36, 0.88) 0%, rgba(10, 14, 24, 0.94) 100%);
  border: 1px solid rgba(255, 255, 255, 0.12);
  box-shadow:
    0 1px 0 rgba(255, 255, 255, 0.14) inset,
    0 34px 90px -24px rgba(0, 0, 0, 0.90);
  overflow: hidden;
}
.closing-monolith .closing-icon {
  width: 64px;
  height: 64px;
  border-radius: 16px;
  margin: 0 auto 22px;
  box-shadow: 0 16px 40px -8px rgba(0, 110, 255, 0.55), 0 0 0 1px rgba(255, 255, 255, 0.20);
}
.closing-monolith h2 {
  margin: 0 auto;
  font-size: clamp(1.9rem, 3.8vw, 44px);
  max-width: 620px;
}
.closing-monolith p {
  margin: 12px auto 0;
  max-width: 480px;
  font-size: 15.5px;
  color: var(--fg1);
}

/* ==========================================================================
   SUBPAGE COMPONENTS (Compare, Guides, FAQ, Changelog)
   ========================================================================== */
.eyebrow {
  display: inline-flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 14px;
}
.eyebrow-num {
  font-family: var(--font-mono);
  font-size: 11.5px;
  font-weight: 500;
  letter-spacing: 0.18em;
  color: var(--accent-bright);
}
.eyebrow-rule {
  width: 24px;
  height: 1px;
  background: rgba(255, 255, 255, 0.24);
}
.eyebrow-label {
  font-family: var(--font-mono);
  font-size: 10.5px;
  letter-spacing: 0.22em;
  text-transform: uppercase;
  color: var(--fg2);
}

.split-h2 {
  font-size: clamp(1.75rem, 3.1vw, 38px);
}

h3 {
  margin: 0 0 8px;
  font-family: var(--font-display);
  font-size: 1.08rem;
  font-weight: 600;
  color: #ffffff;
}

.card-grid-2 {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 16px;
}
.card-grid-2 > :last-child:nth-child(odd) {
  grid-column: 1 / -1;
}
.obs-card {
  padding: 24px;
  border-radius: 18px;
  background: var(--card-bg);
  border: 1px solid var(--border);
}
.obs-card p { margin: 0; font-size: 14.5px; color: var(--fg1); line-height: 1.7; }
.obs-card p + p { margin-top: 10px; }
.obs-card strong { color: #ffffff; }

.card-link {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  margin-top: 16px;
  font-family: var(--font-mono);
  font-size: 12px;
  color: rgba(235, 243, 255, 0.72);
}
.card-link:hover { color: var(--accent-bright); }

/* ==========================================================================
   DISCIPLINED BILINGUAL TABLES (Compare Matrix, Guide Compare, Spec Tables)
   ========================================================================== */
.table-wrap {
  overflow-x: auto;
  -webkit-overflow-scrolling: touch;
  border-radius: 18px;
  background: rgba(10, 14, 24, 0.88);
  border: 1px solid rgba(255, 255, 255, 0.10);
  box-shadow: 0 18px 50px -24px rgba(0, 0, 0, 0.82), inset 0 1px 0 rgba(255, 255, 255, 0.06);
}
table {
  width: 100%;
  border-collapse: separate;
  border-spacing: 0;
  font-size: 13.75px;
  line-height: 1.56;
  font-variant-numeric: tabular-nums;
}
html[lang="zh-Hans"] table {
  font-size: 14px;
  line-height: 1.64;
}

th, td {
  padding: 13px 15px;
  text-align: left;
  border-bottom: 1px solid rgba(255, 255, 255, 0.065);
  border-right: 1px solid rgba(255, 255, 255, 0.04);
  vertical-align: top;
  overflow-wrap: break-word;
}
th:last-child, td:last-child { border-right: 0; }
tbody tr:last-child td { border-bottom: 0; }

thead th {
  font-family: var(--font-body);
  font-size: 12.5px;
  font-weight: 600;
  line-height: 1.4;
  letter-spacing: -0.005em;
  color: rgba(244, 248, 255, 0.90);
  background: rgba(255, 255, 255, 0.04);
  border-bottom: 1px solid rgba(255, 255, 255, 0.11);
  vertical-align: bottom;
}
html[lang="zh-Hans"] thead th {
  font-size: 13px;
  letter-spacing: 0.01em;
}

tbody td {
  color: rgba(220, 230, 248, 0.72);
}
tbody tr:nth-child(even) td {
  background: rgba(255, 255, 255, 0.016);
}
tbody tr:hover td {
  background: rgba(255, 255, 255, 0.038);
}

/* Sticky crisp first column across all tables */
th:first-child,
td:first-child {
  font-weight: 500;
  color: rgba(244, 248, 255, 0.92);
}

/* Compare Matrix (7 columns: Col 1 = Criteria, Col 2 = Our App highlighted!) */
table.compare-matrix {
  table-layout: fixed;
  min-width: 960px;
}
table.compare-matrix th,
table.compare-matrix td {
  padding: 13px 12px;
}
table.compare-matrix thead th {
  font-size: 12.5px;
  overflow-wrap: normal;
  word-break: normal;
}
table.compare-matrix th:nth-child(1),
table.compare-matrix td:nth-child(1) {
  width: 21%;
  position: sticky;
  left: 0;
  z-index: 2;
  background: #0d121f;
  border-right: 1px solid rgba(255, 255, 255, 0.08);
}
table.compare-matrix thead th:nth-child(1) {
  background: #13192a;
  z-index: 3;
}
table.compare-matrix tbody tr:nth-child(even) td:nth-child(1) {
  background: #0f1524;
}
table.compare-matrix tbody tr:hover td:nth-child(1) {
  background: #141c2f;
}

table.compare-matrix th:nth-child(2),
table.compare-matrix td:nth-child(2) {
  width: 16.5%;
  background: rgba(47, 142, 255, 0.095);
  border-left: 1px solid rgba(126, 200, 255, 0.22);
  border-right: 1px solid rgba(126, 200, 255, 0.22);
  color: #f8fbff;
  font-weight: 500;
}
table.compare-matrix thead th:nth-child(2) {
  background: rgba(47, 142, 255, 0.18);
  color: #ffffff;
  font-weight: 700;
  border-bottom-color: rgba(126, 200, 255, 0.34);
}
table.compare-matrix tbody tr:nth-child(even) td:nth-child(2) {
  background: rgba(47, 142, 255, 0.115);
}
table.compare-matrix tbody tr:hover td:nth-child(2) {
  background: rgba(47, 142, 255, 0.155);
}
table.compare-matrix th:nth-child(n+3),
table.compare-matrix td:nth-child(n+3) {
  width: 12.5%;
}

/* Guide 2-col Spec Table */
table.table-cols-2 {
  table-layout: fixed;
}
table.table-cols-2 th:nth-child(1),
table.table-cols-2 td:nth-child(1) {
  width: 34%;
}
table.table-cols-2 th:nth-child(2),
table.table-cols-2 td:nth-child(2) {
  width: 66%;
  color: var(--fg1);
}

/* Guide 4-col Device/Reference Table */
table.table-cols-4 {
  table-layout: fixed;
  min-width: 720px;
}
table.table-cols-4 th:nth-child(1),
table.table-cols-4 td:nth-child(1) { width: 25%; }
table.table-cols-4 th:nth-child(2),
table.table-cols-4 td:nth-child(2) { width: 32%; }
table.table-cols-4 th:nth-child(3),
table.table-cols-4 td:nth-child(3) { width: 21%; }
table.table-cols-4 th:nth-child(4),
table.table-cols-4 td:nth-child(4) { width: 22%; }

/* Guide 5-col Method Comparison Table */
table.table-cols-5 {
  table-layout: fixed;
  min-width: 760px;
}
table.table-cols-5 th:nth-child(1),
table.table-cols-5 td:nth-child(1) {
  width: 24%;
  position: sticky;
  left: 0;
  z-index: 2;
  background: #0d121f;
  border-right: 1px solid rgba(255, 255, 255, 0.08);
}
table.table-cols-5 thead th:nth-child(1) {
  background: #13192a;
  z-index: 3;
}
table.table-cols-5 th:nth-child(n+2),
table.table-cols-5 td:nth-child(n+2) {
  width: 19%;
}

/* Row highlight only when Row 0 represents our app in Guide comparison tables */
tbody tr.highlight-row td {
  background: rgba(47, 142, 255, 0.11);
  color: #f8fbff;
  border-bottom-color: rgba(126, 200, 255, 0.24);
}
tbody tr.highlight-row td:first-child {
  background: #12213d;
  font-weight: 600;
  color: #ffffff;
}
tbody tr.highlight-row:hover td {
  background: rgba(47, 142, 255, 0.15);
}
tbody tr.highlight-row:hover td:first-child {
  background: #15284a;
}

/* Clean semantic scannability inside comparison cells */
.cell-yes {
  color: #86efac;
  font-weight: 600;
}
.cell-no {
  color: rgba(195, 208, 232, 0.44);
}

.faq-list { border-top: 1px solid rgba(255, 255, 255, 0.09); }
.faq-item { padding: 22px 0; border-bottom: 1px solid rgba(255, 255, 255, 0.08); }
.faq-item h3, .faq-item h2 {
  font-family: var(--font-display);
  font-size: 17px;
  font-weight: 600;
  line-height: 1.45;
  letter-spacing: -0.015em;
  margin: 0 0 8px;
  color: #ffffff;
}
.faq-item p { margin: 0; font-size: 15px; line-height: 1.74; color: var(--fg1); max-width: 74ch; }
.faq-item p + p { margin-top: 9px; }

/* Baseline-aligned inline micro-keycap code styling */
code {
  font-family: var(--font-mono);
  font-size: 0.85em;
  line-height: 1.25;
  padding: 0.1em 0.42em;
  margin: 0 0.12em;
  border-radius: 5px;
  background: rgba(255, 255, 255, 0.075);
  border: 1px solid rgba(255, 255, 255, 0.09);
  color: rgba(246, 250, 255, 0.94);
  white-space: nowrap;
  vertical-align: baseline;
}
.code-block {
  position: relative;
  border-radius: 14px;
  padding: 42px 18px 16px;
  background: #070a12;
  border: 1px solid rgba(255, 255, 255, 0.10);
  overflow-x: auto;
  font-family: var(--font-mono);
  font-size: 12.5px;
  line-height: 1.65;
  color: rgba(240, 246, 255, 0.90);
  margin: 14px 0;
}
.code-block pre { margin: 0; white-space: pre; }
.code-block code {
  background: none;
  border: 0;
  padding: 0;
  margin: 0;
  white-space: pre;
}
.copy-btn {
  position: absolute;
  top: 10px;
  right: 10px;
  padding: 5px 12px;
  border-radius: 999px;
  border: 1px solid rgba(255, 255, 255, 0.16);
  background: rgba(255, 255, 255, 0.07);
  color: rgba(255, 255, 255, 0.92);
  font-family: var(--font-mono);
  font-size: 11px;
  cursor: pointer;
}
.copy-btn:hover { background: rgba(255, 255, 255, 0.16); }

.steps-list { margin: 16px 0 0; padding-left: 20px; }
.steps-list li { margin-bottom: 10px; color: var(--fg1); font-size: 14.5px; }
.steps-list strong { color: #ffffff; }
.sha-line {
  font-family: var(--font-mono);
  font-size: 11px;
  color: var(--fg2);
  word-break: break-all;
  margin: 12px 0 0;
}

.release-list { display: grid; gap: 16px; }
.release-item {
  padding: 22px 24px;
  border-radius: 18px;
  background: var(--card-bg);
  border: 1px solid var(--border);
}
.release-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 10px;
  margin-bottom: 10px;
}
.release-head h2 { margin: 0; font-size: 21px; line-height: 1.25; }
.release-date {
  font-family: var(--font-mono);
  font-size: 11.5px;
  color: var(--fg2);
  padding: 3px 10px;
  border-radius: 999px;
  border: 1px solid rgba(255, 255, 255, 0.10);
}
.release-item ul { margin: 8px 0 0; padding-left: 20px; color: var(--fg1); font-size: 14.5px; }
.release-item li { margin-bottom: 6px; }

.breadcrumb {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  margin-bottom: 16px;
  font-family: var(--font-mono);
  font-size: 12px;
  color: var(--fg2);
}
.meta-row {
  display: flex;
  flex-wrap: wrap;
  gap: 8px 14px;
  margin: 0 0 20px;
  font-family: var(--font-mono);
  font-size: 12px;
  color: var(--fg2);
}

/* Minimalist Footer */
.site-footer {
  border-top: 1px solid rgba(255, 255, 255, 0.07);
  padding: 28px 0 60px;
  font-family: var(--font-mono);
  font-size: 11.5px;
  color: var(--fg3);
}
.footer-grid {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 14px 28px;
}
.footer-links { display: flex; flex-wrap: wrap; gap: 10px 16px; }
.footer-links a { color: var(--fg2); }
.footer-links a:hover { color: #ffffff; }

/* Frosted Homebrew & Checksum Modal */
.modal-backdrop {
  position: fixed;
  inset: 0;
  z-index: 120;
  display: none;
  align-items: center;
  justify-content: center;
  padding: 20px;
  background: rgba(4, 6, 12, 0.78);
  backdrop-filter: blur(18px);
}
.modal-backdrop.is-open { display: flex; }
.modal-card {
  width: 100%;
  max-width: 680px;
  border-radius: 22px;
  padding: 26px 28px;
  background: #0b0f1a;
  border: 1px solid rgba(255, 255, 255, 0.14);
  box-shadow: 0 44px 130px rgba(0, 0, 0, 0.94), inset 0 1px 0 rgba(255, 255, 255, 0.10);
}
.modal-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin-bottom: 10px;
}
.modal-close {
  width: 32px;
  height: 32px;
  border-radius: 999px;
  border: 1px solid rgba(255, 255, 255, 0.14);
  background: rgba(255, 255, 255, 0.06);
  color: #ffffff;
  font-size: 16px;
  cursor: pointer;
}
.modal-close:hover { background: rgba(255, 255, 255, 0.16); }

@media (max-width: 960px) {
  .bento-wide { grid-template-columns: 1fr; padding: 26px; }
  .bento-visual, .bento-stack { grid-column: span 12; }
  .trust-strip, .explore-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
  .card-grid-2 { grid-template-columns: 1fr; }
}

@media (max-width: 640px) {
  .container, .nav-bar { padding: 0 16px; }
  .nav-link:not(.nav-lang):not(.nav-icon-btn), .nav-sep { display: none; }
  .hero { padding: 44px 0 64px; }
  .mac-screen { height: 320px; padding: 14px; }
  .mac-win.w-back, .mac-win.w-front { width: 78%; }
  .mc-grid { flex-wrap: wrap; gap: 10px; }
  .mc-card { flex: 1 1 100%; max-width: 100%; height: 92px; margin: 0; }
  .trust-strip, .explore-grid { grid-template-columns: 1fr; }
  .closing-monolith { padding: 40px 22px; }
}

@media (prefers-reduced-motion: reduce) {
  .dock-app.is-active-app.is-pulsing::before { animation: none; display: none; }
  .js-reveal [data-reveal] { opacity: 1; transform: none; transition: none; }
}
"""

INTERACTIVE_JS = """\
<script>
(function () {
  var reduceMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  /* 1. Subtle pointer-tracking specular sheen on Glass Bento cards */
  if (!reduceMotion) {
    document.querySelectorAll('.bento-card').forEach(function (card) {
      card.addEventListener('pointermove', function (e) {
        var r = card.getBoundingClientRect();
        card.style.setProperty('--mx', (e.clientX - r.left) + 'px');
        card.style.setProperty('--my', (e.clientY - r.top) + 'px');
      }, { passive: true });
    });
  }

  /* 2. Progressive scroll-reveal choreography */
  if (!reduceMotion && 'IntersectionObserver' in window) {
    var reveals = document.querySelectorAll('[data-reveal]');
    if (reveals.length) {
      document.documentElement.classList.add('js-reveal');
      var io = new IntersectionObserver(function (entries) {
        entries.forEach(function (entry) {
          if (entry.isIntersecting) {
            entry.target.classList.add('is-visible');
            io.unobserve(entry.target);
          }
        });
      }, { rootMargin: '0px 0px -40px 0px', threshold: 0.05 });
      reveals.forEach(function (el) { io.observe(el); });
    }
  }

  /* 3. Copy buttons & Homebrew Modal */
  document.addEventListener('click', function (e) {
    var copyBtn = e.target.closest('[data-copy]');
    if (copyBtn && navigator.clipboard) {
      navigator.clipboard.writeText(copyBtn.getAttribute('data-copy')).then(function () {
        var prev = copyBtn.textContent;
        copyBtn.textContent = copyBtn.getAttribute('data-copied') || 'Copied';
        setTimeout(function () { copyBtn.textContent = prev; }, 1600);
      });
      return;
    }
    var openModal = e.target.closest('[data-open-brew]');
    if (openModal) {
      var modal = document.getElementById('brew-modal');
      if (modal) { modal.classList.add('is-open'); modal.setAttribute('aria-hidden', 'false'); }
      return;
    }
    if (e.target.closest('[data-close-brew]') || (e.target.id === 'brew-modal')) {
      var m = document.getElementById('brew-modal');
      if (m) { m.classList.remove('is-open'); m.setAttribute('aria-hidden', 'true'); }
    }
  });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape') {
      var m = document.getElementById('brew-modal');
      if (m) { m.classList.remove('is-open'); m.setAttribute('aria-hidden', 'true'); }
    }
  });

  /* 4. Interactive Cinema-Wide DockFlip Display Stage */
  var dockStage = document.getElementById('stage-dock');
  if (dockStage) {
    var mode = 'hide';
    var toggled = false;
    var w1 = document.getElementById('df-w1');
    var w2 = document.getElementById('df-w2');
    var wManual = document.getElementById('df-w-manual');
    var dockBtn = document.getElementById('df-dock-btn');
    var mcLayer = document.getElementById('df-mc-layer');
    var statusEl = document.getElementById('df-stage-status');
    var mcCards = dockStage.querySelectorAll('.mc-card');
    var mcReset = document.getElementById('df-mc-reset');
    var closedCount = 0;

    function resetWindows() {
      toggled = false;
      [w1, w2].forEach(function (el) {
        if (el) el.classList.remove('is-hidden', 'is-minimized', 'is-shaking');
      });
      if (wManual) wManual.classList.toggle('is-shown', mode === 'smart');
    }

    function updateStatus(key) {
      if (!statusEl) return;
      var msg = statusEl.getAttribute('data-' + key);
      if (msg) statusEl.textContent = msg;
    }

    function setMode(nextMode) {
      mode = nextMode;
      dockStage.querySelectorAll('[data-df-tab]').forEach(function (btn) {
        btn.classList.toggle('is-active', btn.getAttribute('data-df-tab') === mode);
      });
      resetWindows();
      var isMc = mode === 'mc';
      if (mcLayer) mcLayer.classList.toggle('is-open', isMc);
      if (isMc) {
        closedCount = 0;
        mcCards.forEach(function (c) { c.classList.remove('is-closed'); });
      }
      updateStatus('ready-' + mode);
    }

    dockStage.querySelectorAll('[data-df-tab]').forEach(function (btn) {
      btn.addEventListener('click', function () { setMode(btn.getAttribute('data-df-tab')); });
    });

    if (dockBtn) {
      dockBtn.addEventListener('click', function () {
        dockBtn.classList.remove('is-pulsing');
        if (mode === 'mc') { setMode('hide'); return; }
        if (mode === 'native') {
          [w1, w2].forEach(function (el) {
            if (!el) return;
            el.classList.remove('is-shaking');
            void el.offsetWidth;
            el.classList.add('is-shaking');
          });
          updateStatus('done-native');
          return;
        }
        toggled = !toggled;
        [w1, w2].forEach(function (el) {
          if (!el) return;
          el.classList.remove('is-hidden', 'is-minimized');
          if (toggled) el.classList.add(mode === 'hide' ? 'is-hidden' : 'is-minimized');
        });
        updateStatus((toggled ? 'done-' : 'ready-') + mode);
      });
    }

    function closeMcCard(card) {
      if (card.classList.contains('is-closed')) return;
      card.classList.add('is-closed');
      closedCount++;
      updateStatus(closedCount >= mcCards.length ? 'mc-all' : 'mc-one');
    }
    mcCards.forEach(function (card) {
      card.addEventListener('contextmenu', function (e) {
        e.preventDefault();
        closeMcCard(card);
      });
      card.addEventListener('click', function () {
        closeMcCard(card);
      });
    });
    if (mcReset) {
      mcReset.addEventListener('click', function () {
        closedCount = 0;
        mcCards.forEach(function (c) { c.classList.remove('is-closed'); });
        updateStatus('ready-mc');
      });
    }
    setMode('hide');
  }

  /* 5. Interactive Cinema-Wide TopSwitch Display Stage */
  var barStage = document.getElementById('stage-menubar');
  if (barStage) {
    var tsMode = 'spaces';
    var spaceIdx = 1;
    var appIdx = 0;
    var lastWheel = 0;
    var track = document.getElementById('ts-space-track');
    var hud = document.getElementById('ts-cmdtab-overlay');
    var guard = document.getElementById('ts-guard-overlay');
    var barZone = document.getElementById('ts-menubar-zone');
    var pips = barStage.querySelectorAll('.space-pip');
    var apps = barStage.querySelectorAll('.cmdtab-app');
    var statusEl = document.getElementById('ts-stage-status');

    function renderTs() {
      if (track) track.style.transform = 'translateX(-' + (spaceIdx * 33.3333) + '%)';
      pips.forEach(function (p, i) { p.classList.toggle('active', i === spaceIdx); });
      if (hud) hud.classList.toggle('is-open', tsMode === 'apps');
      if (guard) guard.classList.toggle('is-open', tsMode === 'guard');
      apps.forEach(function (a, i) { a.classList.toggle('selected', i === appIdx); });
      if (statusEl) {
        if (tsMode === 'guard') {
          statusEl.textContent = statusEl.getAttribute('data-guard-msg');
        } else if (tsMode === 'apps') {
          statusEl.textContent = statusEl.getAttribute('data-app-prefix') + ' · ' + apps[appIdx].textContent;
        } else {
          statusEl.textContent = statusEl.getAttribute('data-space-prefix') + ' ' + (spaceIdx + 1) + ' / 3';
        }
      }
    }
    function step(dir) {
      if (tsMode === 'guard') return;
      if (tsMode === 'apps') {
        appIdx = (appIdx + dir + apps.length) % apps.length;
      } else {
        spaceIdx = Math.max(0, Math.min(2, spaceIdx + dir));
      }
      renderTs();
    }
    barStage.querySelectorAll('[data-ts-tab]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        tsMode = btn.getAttribute('data-ts-tab');
        barStage.querySelectorAll('[data-ts-tab]').forEach(function (b) {
          b.classList.toggle('is-active', b === btn);
        });
        renderTs();
      });
    });
    if (barZone) {
      barZone.addEventListener('wheel', function (e) {
        if (tsMode === 'guard') return;
        e.preventDefault();
        var now = Date.now();
        if (now - lastWheel < 220) return;
        lastWheel = now;
        var delta = Math.abs(e.deltaX) > Math.abs(e.deltaY) ? e.deltaX : e.deltaY;
        if (delta !== 0) step(delta > 0 ? 1 : -1);
      }, { passive: false });
    }
    barStage.querySelectorAll('[data-ts-step]').forEach(function (btn) {
      btn.addEventListener('click', function () { step(parseInt(btn.getAttribute('data-ts-step'), 10)); });
    });
    renderTs();
  }
})();
</script>"""

GITHUB_SVG = '<svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 .5C5.65.5.5 5.65.5 12c0 5.08 3.29 9.38 7.86 10.9.58.1.79-.25.79-.56v-2.16c-3.2.7-3.87-1.36-3.87-1.36-.52-1.33-1.28-1.68-1.28-1.68-1.05-.72.08-.7.08-.7 1.16.08 1.77 1.19 1.77 1.19 1.03 1.77 2.71 1.26 3.37.96.1-.75.4-1.26.73-1.55-2.55-.29-5.24-1.28-5.24-5.68 0-1.25.45-2.28 1.18-3.08-.12-.29-.51-1.46.11-3.05 0 0 .97-.31 3.17 1.18a11 11 0 0 1 5.78 0c2.2-1.49 3.17-1.18 3.17-1.18.62 1.59.23 2.76.11 3.05.74.8 1.18 1.83 1.18 3.08 0 4.41-2.69 5.39-5.26 5.67.42.36.78 1.07.78 2.16v3.2c0 .31.21.67.8.56A11.51 11.51 0 0 0 23.5 12C23.5 5.65 18.35.5 12 .5Z"/></svg>'
TERMINAL_SVG = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="4 17 10 11 4 5"/><line x1="12" y1="19" x2="20" y2="19"/></svg>'
DOWNLOAD_SVG = '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>'
FINDER_ICON_SVG = '<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M8 9v2M16 9v2M7.5 15.5c1.3 1.3 3 2 4.5 2s3.2-.7 4.5-2"/><path d="M12.5 5c-.7 2.4-1 5.2-.5 8.5h2"/></svg>'
PREVIEW_ICON_SVG = '<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="4" y="3" width="16" height="18" rx="3"/><line x1="8" y1="9" x2="16" y2="9"/><line x1="8" y1="13" x2="13" y2="13"/></svg>'
MAIL_ICON_SVG = '<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="5" width="18" height="14" rx="2.5"/><polyline points="3 7 12 13 21 7"/></svg>'
NOTES_ICON_SVG = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M5 4h14v16H5z"/><line x1="8" y1="9" x2="16" y2="9"/><line x1="8" y1="13" x2="14" y2="13"/></svg>'
SLIDERS_ICON_SVG = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><line x1="4" y1="8" x2="20" y2="8"/><line x1="4" y1="16" x2="20" y2="16"/><circle cx="9" cy="8" r="2.2" fill="currentColor"/><circle cx="15" cy="16" r="2.2" fill="currentColor"/></svg>'
LAYERS_ICON_SVG = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polygon points="12 3 21 8 12 13 3 8 12 3"/><polyline points="3 13 12 18 21 13"/><polyline points="3 18 12 23 21 18"/></svg>'


def esc(value: str) -> str:
    return html.escape(str(value), quote=True)


def render_inline(text: str) -> str:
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
        zh_items: list[str] = []
        en_items: list[str] = []
        for ln in lines[1:]:
            s = ln.strip()
            if not s or s.startswith("支持 macOS 13") or s.startswith("<!--"):
                continue
            content = s[2:].strip() if s.startswith("- ") else s
            content = re.sub(r"\[([^\]]+)\]\((?!https?://)[^)]+\)", r"\1", content)
            if re.search(r"[\u4e00-\u9fff]", content):
                zh_items.append(content)
            else:
                en_items.append(content)
        if not en_items and zh_items:
            en_items = zh_items[:]
        if not zh_items and en_items:
            zh_items = en_items[:]
        releases.append({"version": ver, "tag": tag, "date": date, "en": en_items, "zh": zh_items})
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
        "sameAs": [repo_url, f"{repo_url}/releases/latest"],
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


def build_howto_schema(title: str, desc: str, steps: list[dict[str, str]], step_url: str, min_macos: str) -> dict[str, Any]:
    return {
        "@type": "HowTo",
        "name": strip_md(title),
        "description": strip_md(desc),
        "totalTime": "PT2M",
        "tool": [{"@type": "HowToTool", "name": f"Mac running macOS {min_macos} or later"}],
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
            {"@type": "ListItem", "position": idx + 1, "name": name, "item": url}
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
<html lang="{esc(loc['lang'])}" data-app="{esc(cfg['repo'])}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{esc(title)}</title>
  <meta name="description" content="{esc(description)}">
  <meta name="robots" content="{esc(robots_content)}">
  <meta name="author" content="{esc(cfg['owner'])}">{ver_block}
  <meta name="theme-color" content="#06080e">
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
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=IBM+Plex+Mono:wght@400;500&family=Inter:wght@400;500;600&family=Plus+Jakarta+Sans:wght@400;500;600;700&display=swap">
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


def render_backdrop() -> str:
    return (
        '<div class="edge-backdrop" aria-hidden="true">'
        '<div class="edge-grid"></div>'
        '<div class="edge-aurora"></div>'
        '</div>'
    )


def render_divider(label: str = "") -> str:
    return '<div class="divider-wrap" aria-hidden="true"><div class="divider-line"></div></div>'


def render_eyebrow(num: str, label: str) -> str:
    return (
        f'<div class="eyebrow">'
        f'<span class="eyebrow-num">{esc(num)}</span>'
        f'<span class="eyebrow-rule" aria-hidden="true"></span>'
        f'<span class="eyebrow-label">{esc(label)}</span>'
        f'</div>'
    )


def render_header(cfg: dict[str, Any], lang: str, rel_path: str, page_kind: str, counterpart_rel: str) -> str:
    loc = cfg["locales"][lang]
    nav = loc["nav"]
    prefix = asset_prefix(rel_path)
    home_href = f"{prefix}" if lang == "en" else f"{prefix}zh/"
    compare_href = f"{prefix}compare/" if lang == "en" else f"{prefix}zh/compare/"
    faq_href = f"{prefix}faq/" if lang == "en" else f"{prefix}zh/faq/"
    changelog_href = f"{prefix}changelog/" if lang == "en" else f"{prefix}zh/changelog/"
    switch_href = f"{prefix}{counterpart_rel.strip('/')}/" if counterpart_rel.strip("/") else f"{prefix}"
    switch_label = "中文" if lang == "en" else "EN"
    switch_lang = "zh-Hans" if lang == "en" else "en"
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"
    dl_href = "#install" if page_kind == "home" else f"{repo_url}/releases/latest"

    def current(kind: str) -> str:
        return ' aria-current="page"' if page_kind == kind else ""

    return f"""\
<a class="skip-link" href="#main">{esc(nav['skip'])}</a>
<header class="site-header">
  <div class="nav-bar">
    <a class="brand" href="{home_href}">
      <img src="{prefix}assets/app-icon.png" width="26" height="26" alt="{esc(cfg['app_name'])} icon">
      <span>{esc(cfg['app_name'])}</span>
    </a>
    <nav class="site-nav" aria-label="{esc(nav['aria_label'])}">
      <a class="nav-link" href="{compare_href}"{current('compare')}>{esc(nav['compare'])}</a>
      <a class="nav-link" href="{faq_href}"{current('faq')}>{esc(nav['faq'])}</a>
      <a class="nav-link" href="{changelog_href}"{current('changelog')}>{esc(nav['changelog'])}</a>
      <span class="nav-sep" aria-hidden="true"></span>
      <a class="nav-link nav-lang" href="{switch_href}" hreflang="{switch_lang}" title="Switch language">{switch_label}</a>
      <a class="nav-link nav-icon-btn" href="{esc(repo_url)}" aria-label="GitHub">{GITHUB_SVG}</a>
      <a class="nav-dl" href="{esc(dl_href)}">{esc(nav['download'])}</a>
    </nav>
  </div>
</header>"""


def render_brew_modal(cfg: dict[str, Any], meta: dict[str, str], lang: str) -> str:
    loc = cfg["locales"][lang]
    brew_cmd = "\n".join(cfg["brew_commands"])
    title = loc["install_brew_title"]
    note = loc["install_brew_note"]
    steps_li = "\n".join(
        f"        <li><strong>{esc(s['title'])}</strong> — {render_inline(s['body'])}</li>"
        for s in loc["setup_steps"]
    )
    return f"""\
<div class="modal-backdrop" id="brew-modal" role="dialog" aria-modal="true" aria-labelledby="brew-modal-title" aria-hidden="true">
  <div class="modal-card">
    <div class="modal-head">
      <h3 id="brew-modal-title" style="margin:0;">{esc(title)}</h3>
      <button class="modal-close" type="button" data-close-brew aria-label="Close">×</button>
    </div>
    <p style="margin:0 0 12px; color:var(--fg1); font-size:14.5px;">{render_inline(loc['install_brew_body'])}</p>
    <div class="code-block">
      <button class="copy-btn" type="button" data-copy="{esc(brew_cmd)}" data-copied="{esc(loc['copied'])}">{esc(loc['copy'])}</button>
      <pre><code>{esc(brew_cmd)}</code></pre>
    </div>
    <p style="margin:0 0 14px; color:var(--fg2); font-size:13px;">{render_inline(note)}</p>
    <ol class="steps-list" style="margin:0; font-size:13.5px;">
{steps_li}
    </ol>
    <p class="sha-line">DMG SHA-256 ({esc(meta['tag'])}): {esc(meta['sha256'])}</p>
  </div>
</div>"""


def render_footer(cfg: dict[str, Any], meta: dict[str, str], lang: str, rel_path: str) -> str:
    loc = cfg["locales"][lang]
    prefix = asset_prefix(rel_path)
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"
    companion = cfg["companion"]
    comp_url = companion["site_url"] if lang == "en" else companion["site_url"].rstrip("/") + "/zh/"
    compare_href = f"{prefix}compare/" if lang == "en" else f"{prefix}zh/compare/"
    faq_href = f"{prefix}faq/" if lang == "en" else f"{prefix}zh/faq/"
    changelog_href = f"{prefix}changelog/" if lang == "en" else f"{prefix}zh/changelog/"
    f_copy = loc["footer"]

    return f"""\
<footer class="site-footer">
  <div class="container footer-grid">
    <div>
      {esc(cfg['app_name'])} {esc(meta['tag'])} · macOS 13+ Universal · {esc(f_copy['updated'])} <time datetime="{esc(meta['date_modified'])}">{esc(meta['date_modified'])}</time>
    </div>
    <div class="footer-links">
      <a href="{compare_href}">{esc(loc['nav']['compare'])}</a>
      <a href="{faq_href}">{esc(loc['nav']['faq'])}</a>
      <a href="{changelog_href}">{esc(f_copy['changelog'])}</a>
      <a href="{esc(repo_url)}/blob/main/docs/SECURITY.md">{esc(f_copy['privacy'])}</a>
      <a href="{prefix}feed.xml">Atom</a>
      <a href="{prefix}llms.txt">llms.txt</a>
      <a href="{esc(comp_url)}">{esc(companion['name'])}</a>
      <a href="{esc(repo_url)}">GitHub</a>
      <a href="{esc(repo_url)}/blob/main/LICENSE">MIT</a>
    </div>
  </div>
</footer>"""


def render_simulator(cfg: dict[str, Any], lang: str) -> str:
    is_zh = lang == "zh"
    if cfg["repo"] == "dock-flip":
        t_hide = "隐藏应用" if is_zh else "Hide App"
        t_smart = "智能收起" if is_zh else "Smart Minimize"
        t_mc = "调度中心右键关窗" if is_zh else "Mission Control Close"
        t_native = "对比：原生行为" if is_zh else "Compare: macOS Default"

        rd_hide = "点按底部高亮的「预览」图标：一键隐藏或还原全部窗口" if is_zh else "Click the glowing Preview icon in the Dock to hide or restore"
        dn_hide = "已隐藏全部窗口 · 程序坞右侧零缩略图，再点一次即刻还原" if is_zh else "All windows hidden · 0 Dock thumbnails — click again to restore"
        rd_smart = "点按高亮图标：仅收放当前可见窗口，不动手动最小化窗" if is_zh else "Click Preview: minimizes active group while keeping manual window untouched"
        dn_smart = "已智能收起 2 个窗口 · 手动最小化窗口原样保留" if is_zh else "Minimized 2 active windows · manually minimized window untouched"
        rd_mc = "在任意窗口预览卡片上右键（或单击）即可直接关闭，保持概览开启" if is_zh else "Right-click (or click) any window preview to close it inside Mission Control"
        mc_one = "已关闭预览窗 · 调度中心保持开启，可继续快速清理" if is_zh else "Window closed · Mission Control stays open for rapid cleanup"
        mc_all = "全部预览窗已关闭 · 点「重置预览」可重新体验" if is_zh else "All previews cleared · click Reset to try again"
        rd_native = "原生 macOS 下点按当前前台应用的程序坞图标试试" if is_zh else "Try clicking the frontmost Preview icon under native macOS"
        dn_native = "无任何响应（macOS 默认不支持点按前台图标收起）" if is_zh else "No action — macOS ignores clicks on the active app's Dock icon"

        w_manual_lbl = "已手动最小化的参考窗口" if is_zh else "Manually minimized reference window"
        w_manual_ok = "保持原状" if is_zh else "untouched"
        mc_close_lbl = "右键关闭" if is_zh else "Right-click to close"
        mc_reset_lbl = "重置预览" if is_zh else "Reset previews"
        spec_chip = "原生程序坞 · 零侵入" if is_zh else "Native Dock · 0 Hacks"

        return f"""\
      <div class="stage-outer" id="stage-dock">
        <div class="stage-glow" aria-hidden="true"></div>
        <div class="stage-tabs-wrap">
          <div class="stage-tabs" role="tablist" aria-label="Interactive demo modes">
            <button class="stage-tab is-active" type="button" role="tab" data-df-tab="hide">{esc(t_hide)}</button>
            <button class="stage-tab" type="button" role="tab" data-df-tab="smart">{esc(t_smart)}</button>
            <button class="stage-tab" type="button" role="tab" data-df-tab="mc">{esc(t_mc)}</button>
            <button class="stage-tab" type="button" role="tab" data-df-tab="native">{esc(t_native)}</button>
          </div>
        </div>

        <div class="mac-display">
          <div class="mac-menubar">
            <div class="mac-menubar-left">
              <span> Preview</span><span>File</span><span>Edit</span><span>View</span><span>Window</span>
            </div>
            <div class="mac-menubar-right">
              <span>Desktop 1</span><span>10:09</span>
            </div>
          </div>

          <div class="mac-screen">
            <div class="df-workspace">
              <div class="mac-win w-back" id="df-w1">
                <div class="win-head">
                  <div class="win-lights"><span></span><span></span><span></span></div>
                  <span class="win-title">Architecture.pdf</span>
                </div>
                <div class="win-lines">
                  <div class="win-line"></div>
                  <div class="win-line w70"></div>
                  <div class="win-line w45"></div>
                </div>
              </div>
              <div class="mac-win w-front" id="df-w2">
                <div class="win-head">
                  <div class="win-lights"><span></span><span></span><span></span></div>
                  <span class="win-title">Release-Notes.pdf · Active</span>
                </div>
                <div class="win-lines">
                  <div class="win-line"></div>
                  <div class="win-line w70"></div>
                  <div class="win-line w45"></div>
                </div>
              </div>
              <div class="mac-win w-manual" id="df-w-manual">
                <span class="win-title">{esc(w_manual_lbl)}</span>
                <span class="win-pill-ok">✓ {esc(w_manual_ok)}</span>
              </div>
            </div>

            <div class="mc-layer" id="df-mc-layer">
              <div class="mc-spaces-bar">
                <span class="mc-space-thumb is-cur">Desktop 1</span>
                <span class="mc-space-thumb">Desktop 2</span>
                <span class="mc-space-thumb">Desktop 3</span>
              </div>
              <div class="mc-grid">
                <div class="mc-card" role="button" tabindex="0">
                  <div class="win-head"><div class="win-lights"><span></span><span></span><span></span></div><span class="win-title">Safari</span></div>
                  <div class="win-lines"><div class="win-line"></div><div class="win-line w70"></div></div>
                  <span class="mc-close-hint">× {esc(mc_close_lbl)}</span>
                </div>
                <div class="mc-card" role="button" tabindex="0">
                  <div class="win-head"><div class="win-lights"><span></span><span></span><span></span></div><span class="win-title">Preview</span></div>
                  <div class="win-lines"><div class="win-line"></div><div class="win-line w45"></div></div>
                  <span class="mc-close-hint">× {esc(mc_close_lbl)}</span>
                </div>
                <div class="mc-card" role="button" tabindex="0">
                  <div class="win-head"><div class="win-lights"><span></span><span></span><span></span></div><span class="win-title">Notes</span></div>
                  <div class="win-lines"><div class="win-line w70"></div><div class="win-line w45"></div></div>
                  <span class="mc-close-hint">× {esc(mc_close_lbl)}</span>
                </div>
              </div>
              <button class="mc-reset-btn" id="df-mc-reset" type="button">{esc(mc_reset_lbl)}</button>
            </div>

            <div class="mac-dock-wrap">
              <div class="mac-dock">
                <span class="dock-app dock-ico-finder" aria-hidden="true">{FINDER_ICON_SVG}</span>
                <button class="dock-app is-active-app is-pulsing" id="df-dock-btn" type="button" aria-label="Preview (Active Dock Icon)">{PREVIEW_ICON_SVG}</button>
                <span class="dock-app dock-ico-notes" aria-hidden="true">{NOTES_ICON_SVG}</span>
                <span class="dock-app dock-ico-mail" aria-hidden="true">{MAIL_ICON_SVG}</span>
              </div>
            </div>
          </div>

          <div class="stage-status-bar">
            <span class="stage-status-msg">
              <span class="live-dot" aria-hidden="true"></span>
              <span id="df-stage-status"
                data-ready-hide="{esc(rd_hide)}" data-done-hide="{esc(dn_hide)}"
                data-ready-smart="{esc(rd_smart)}" data-done-smart="{esc(dn_smart)}"
                data-ready-mc="{esc(rd_mc)}" data-mc-one="{esc(mc_one)}" data-mc-all="{esc(mc_all)}"
                data-ready-native="{esc(rd_native)}" data-done-native="{esc(dn_native)}">{esc(rd_hide)}</span>
            </span>
            <span class="stage-spec-chip">{esc(spec_chip)}</span>
          </div>
        </div>
      </div>"""

    # TopSwitch cinema-wide interactive menu-bar display stage
    t_spaces = "顶栏滚轮切桌面" if is_zh else "Scroll Spaces"
    t_apps = "⌥ 驱动原生 ⌘Tab" if is_zh else "⌥ Option + Scroll (⌘Tab)"
    t_guard = "窗口起滑防误切" if is_zh else "Window Scroll Guard"
    bar_cue = "在此菜单栏任意位置滚动滚轮 / 双指滑动" if is_zh else "Scroll wheel or swipe anywhere on this bar"
    sp_prefix = "当前位于桌面" if is_zh else "Active Space"
    ap_prefix = "原生 ⌘Tab 选中" if is_zh else "Native ⌘Tab Active"
    guard_msg = "在窗口内容内滚动时，即使指针飘进顶栏也不会误切桌面" if is_zh else "Scroll inside Safari below — drifting upward never misfires a Space switch"
    rows_html = "\n".join(
        f'<div class="scroll-row"><span>{i:02d}</span><span class="scroll-row-bar"></span></div>'
        for i in range(1, 15)
    )

    return f"""\
      <div class="stage-outer" id="stage-menubar">
        <div class="stage-glow" aria-hidden="true"></div>
        <div class="stage-tabs-wrap">
          <div class="stage-tabs" role="tablist" aria-label="Interactive demo modes">
            <button class="stage-tab is-active" type="button" role="tab" data-ts-tab="spaces">{esc(t_spaces)}</button>
            <button class="stage-tab" type="button" role="tab" data-ts-tab="apps">{esc(t_apps)}</button>
            <button class="stage-tab" type="button" role="tab" data-ts-tab="guard">{esc(t_guard)}</button>
          </div>
        </div>

        <div class="mac-display">
          <div class="mac-menubar mac-menubar-live" id="ts-menubar-zone">
            <div class="mac-menubar-left">
              <span> TopSwitch</span>
              <span class="menubar-cue-pill">{esc(bar_cue)}</span>
            </div>
            <div class="mac-menubar-right">
              <span class="mini-spaces-dots"><span class="space-pip"></span><span class="space-pip active"></span><span class="space-pip"></span></span>
              <span>10:09</span>
            </div>
          </div>

          <div class="mac-screen">
            <div class="ts-viewport">
              <div class="space-track" id="ts-space-track">
                <div class="space-slide">
                  <div class="space-desktop-card space-d1">
                    <div class="space-label-row"><div class="win-lights"><span></span><span></span><span></span></div><span class="space-badge">Desktop 1</span></div>
                    <div class="win-lines"><div class="win-line"></div><div class="win-line w70"></div><div class="win-line w45"></div></div>
                    <span class="win-title">Mail &amp; Calendar · Inbox</span>
                  </div>
                </div>
                <div class="space-slide">
                  <div class="space-desktop-card space-d2">
                    <div class="space-label-row"><div class="win-lights"><span></span><span></span><span></span></div><span class="space-badge">Desktop 2</span></div>
                    <div class="win-lines"><div class="win-line"></div><div class="win-line w70"></div><div class="win-line w45"></div></div>
                    <span class="win-title">Xcode &amp; Terminal · Main Workspace</span>
                  </div>
                </div>
                <div class="space-slide">
                  <div class="space-desktop-card space-d3">
                    <div class="space-label-row"><div class="win-lights"><span></span><span></span><span></span></div><span class="space-badge">Desktop 3</span></div>
                    <div class="win-lines"><div class="win-line"></div><div class="win-line w70"></div><div class="win-line w45"></div></div>
                    <span class="win-title">Figma &amp; Docs · Reference</span>
                  </div>
                </div>
              </div>

              <div class="cmdtab-overlay" id="ts-cmdtab-overlay">
                <div class="cmdtab-box">
                  <span class="win-title">macOS Native ⌘Tab Switcher</span>
                  <div class="cmdtab-row">
                    <span class="cmdtab-app selected">Xcode</span>
                    <span class="cmdtab-app">Safari</span>
                    <span class="cmdtab-app">Term</span>
                    <span class="cmdtab-app">Mail</span>
                  </div>
                </div>
              </div>

              <div class="guard-overlay" id="ts-guard-overlay">
                <div class="guard-win">
                  <div class="win-head"><div class="win-lights"><span></span><span></span><span></span></div><span class="win-title">Safari · Scroll Guard Active</span></div>
                  <div class="scroll-feed" tabindex="0" aria-label="Scroll guard demo list">
{rows_html}
                  </div>
                </div>
              </div>
            </div>
          </div>

          <div class="stage-status-bar">
            <span class="stage-status-msg">
              <span class="live-dot" aria-hidden="true"></span>
              <span id="ts-stage-status"
                data-space-prefix="{esc(sp_prefix)}"
                data-app-prefix="{esc(ap_prefix)}"
                data-guard-msg="{esc(guard_msg)}">{esc(sp_prefix)} 2 / 3</span>
            </span>
            <div class="stage-controls">
              <button class="step-btn" type="button" data-ts-step="-1" aria-label="Previous">←</button>
              <button class="step-btn" type="button" data-ts-step="1" aria-label="Next">→</button>
              <span class="stage-spec-chip">250 ms · 22 pt</span>
            </div>
          </div>
        </div>
      </div>"""


def render_home(cfg: dict[str, Any], meta: dict[str, str], lang: str) -> str:
    loc = cfg["locales"][lang]
    mos = loc["mos"]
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

    home_faqs = loc["faqs"][:5]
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

    s02_chips = "\n".join(
        f'              <div class="chip-row"><strong>{esc(r["k"])}</strong><span>{render_inline(r["v"])}</span></div>'
        for r in mos["s02_rows"]
    )
    trust_html = "\n".join(
        f'        <div class="trust-cell"><p class="trust-title">{esc(t["title"])}</p><p class="trust-desc">{esc(t["desc"])}</p></div>'
        for t in mos["trust_items"]
    )
    faq_acc_html = "\n".join(
        f"""\
        <details class="faq-acc-item">
          <summary>{esc(item['q'])}</summary>
          <div class="faq-acc-body">
            {"".join(f"<p>{render_inline(p)}</p>" for p in item['a'])}
          </div>
        </details>"""
        for item in home_faqs
    )

    guide_prefix = "guides/" if lang == "en" else "zh/guides/"
    guide_tag = "指南" if lang == "zh" else "GUIDE"
    compare_tag = "对比" if lang == "zh" else "COMPARE"
    changelog_tag = "更新" if lang == "zh" else "RELEASES"
    explore_tiles = [
        f"""\
        <a class="explore-tile" href="{compare_href}">
          <div>
            <span class="explore-tag">{compare_tag}</span>
            <h3>{esc(loc['nav']['compare'])}</h3>
            <p>{esc(mos['explore_compare_desc'])}</p>
          </div>
          <span class="explore-arrow">{esc(loc['nav']['compare'])} →</span>
        </a>"""
    ]
    for g in loc["guides"]:
        g_href = f"{prefix}{guide_prefix}{esc(g['slug'])}/"
        explore_tiles.append(
            f"""\
        <a class="explore-tile" href="{g_href}">
          <div>
            <span class="explore-tag">{guide_tag}</span>
            <h3>{esc(g['breadcrumb'])}</h3>
            <p>{esc(strip_md(g['card_summary']))}</p>
          </div>
          <span class="explore-arrow">{esc(loc['read_guide'])} →</span>
        </a>"""
        )
    explore_tiles.append(
        f"""\
        <a class="explore-tile" href="{changelog_href}">
          <div>
            <span class="explore-tag">{changelog_tag}</span>
            <h3>{esc(loc['nav']['changelog'])}</h3>
            <p>{esc(mos['explore_changelog_desc'])}</p>
          </div>
          <span class="explore-arrow">{esc(meta['tag'])} →</span>
        </a>"""
    )
    explore_html = "\n".join(explore_tiles)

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
{render_backdrop()}
{render_header(cfg, lang, rel_path, 'home', counterpart_rel)}
<main id="main">
  <section class="hero">
    <div class="container">
      <div class="hero-icon-wrap">
        <img class="hero-app-icon" src="{prefix}assets/app-icon.png" width="56" height="56" alt="{esc(cfg['app_name'])} icon">
      </div>
      <div>
        <span class="hero-eyebrow-pill">{esc(mos['hero_pill'])}</span>
      </div>
      <h1 class="hero-title">
        {esc(mos['hero_line1'])}<br>
        {esc(mos['hero_line2_pre'])}<span class="hero-accent">{esc(mos['hero_line2_accent'])}</span>{esc(mos['hero_line2_post'])}
      </h1>
      <p class="hero-lead">{render_inline(mos['hero_lead'])}</p>
      <div class="cta-row" id="install">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{DOWNLOAD_SVG}<span>{esc(mos['cta_primary'])}</span></a>
        <button class="btn btn-secondary" type="button" data-open-brew>{TERMINAL_SVG}<span>{esc(loc['cta_brew'])}</span></button>
        <a class="btn-ghost-link" href="{esc(repo_url)}">{GITHUB_SVG}<span>GitHub ↗</span></a>
      </div>
      <p class="hero-meta">{esc(mos['hero_meta'])}</p>
{render_simulator(cfg, lang)}
    </div>
  </section>

  <section class="section-bento" id="features" aria-labelledby="bento-heading" data-reveal>
    <div class="container">
      <div class="section-intro">
        <span class="topic-badge">{SLIDERS_ICON_SVG}<span>{esc(mos['bento_badge'])}</span></span>
        <h2 id="bento-heading">{esc(mos['bento_heading'])}</h2>
        <p class="section-lead">{esc(mos['bento_lead'])}</p>
      </div>

      <div class="bento-grid">
        <article class="bento-card bento-wide">
          <div class="bento-copy">
            <span class="topic-badge">{esc(mos['s02_eyebrow'])}</span>
            <h3>{esc(mos['s02_title'])}</h3>
            <p>{render_inline(mos['s02_body'])}</p>
            <div class="chip-list">
{s02_chips}
            </div>
          </div>
          <div class="wallpaper-stage">
            <img src="{prefix}assets/{esc(mos['s02_img'])}" width="{mos['s02_w']}" height="{mos['s02_h']}" alt="{esc(mos['s02_alt'])}" loading="lazy" decoding="async">
          </div>
        </article>

        <article class="bento-card bento-visual">
          <div class="wallpaper-stage">
            <img src="{prefix}assets/{esc(mos['s03_img'])}" width="{mos['s03_w']}" height="{mos['s03_h']}" alt="{esc(mos['s03_alt'])}" loading="lazy" decoding="async">
          </div>
          <div class="bento-copy">
            <span class="topic-badge">{esc(mos['s03_eyebrow'])}</span>
            <h3>{esc(mos['s03_title'])}</h3>
            <p>{render_inline(mos['s03_body'])}</p>
          </div>
        </article>

        <div class="bento-stack">
          <article class="bento-card bento-tile">
            <div class="bento-stat">{esc(mos['bento_stat_val'])}</div>
            <div>
              <h3>{esc(mos['bento_stat_title'])}</h3>
              <p>{esc(mos['bento_stat_desc'])}</p>
            </div>
          </article>
          <article class="bento-card bento-tile">
            <span class="bento-icon-pill" aria-hidden="true">{LAYERS_ICON_SVG}</span>
            <div>
              <h3>{esc(mos['bento_side_title'])}</h3>
              <p>{esc(mos['bento_side_desc'])}</p>
            </div>
          </article>
        </div>
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section-secondary" aria-label="{esc(loc['facts_aria'])}" data-reveal>
    <div class="container">
      <div class="trust-strip">
{trust_html}
      </div>
    </div>
  </section>

  <section class="section-secondary" aria-labelledby="faq-heading" data-reveal>
    <div class="container container-narrow">
      <p class="secondary-eyebrow">FAQ</p>
      <h2 class="secondary-h2" id="faq-heading">{esc(mos['faq_title'])}</h2>
      <div class="faq-accordion">
{faq_acc_html}
      </div>
      <a class="card-link" href="{faq_href}">{esc(loc['faq_more_link'])} →</a>
    </div>
  </section>

  <section class="section-secondary" aria-labelledby="explore-heading" data-reveal>
    <div class="container">
      <p class="secondary-eyebrow">{esc(mos['explore_eyebrow'])}</p>
      <h2 class="secondary-h2" id="explore-heading">{esc(mos['explore_title'])}</h2>
      <div class="explore-grid">
{explore_html}
      </div>
      <div class="companion-strip">
        <div class="companion-left">
          <div class="companion-badge-art" aria-hidden="true"><span></span><span></span></div>
          <div class="companion-copy">
            <strong>{esc(mos['companion_label'])} · {esc(companion['name'])}</strong>
            <p>{esc(mos['companion_one_liner'])}</p>
          </div>
        </div>
        <a class="companion-pill" href="{esc(comp_url)}">{esc(loc['companion_cta'])} →</a>
      </div>
    </div>
  </section>

  <section class="closing-section" data-reveal>
    <div class="container">
      <div class="closing-monolith">
        <img class="closing-icon" src="{prefix}assets/app-icon.png" width="64" height="64" alt="{esc(cfg['app_name'])} icon">
        <h2>{esc(mos['closing_line1'])}<br>{esc(mos['closing_line2'])}</h2>
        <p>{esc(mos['closing_sub'])}</p>
        <div class="cta-row">
          <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{DOWNLOAD_SVG}<span>{esc(mos['cta_primary'])}</span></a>
          <button class="btn btn-secondary" type="button" data-open-brew>{TERMINAL_SVG}<span>{esc(loc['cta_brew'])}</span></button>
        </div>
      </div>
    </div>
  </section>
</main>
{render_footer(cfg, meta, lang, rel_path)}
{render_brew_modal(cfg, meta, lang)}
{INTERACTIVE_JS}
</body>
</html>
"""


def render_table_cell(text: str, *, is_featured: bool = False, semantic: bool = False) -> str:
    raw = text.strip()
    if semantic:
        if raw in ("No", "N/A", "不支持", "无"):
            return f'<span class="cell-no">{esc(raw)}</span>'
        if is_featured and (
            raw in ("Yes", "支持", "保留", "内置", "Built-in")
            or raw.startswith(("Yes ", "Yes(", "支持（", "支持(", "保留（", "内置（", "双支持（"))
        ):
            return f'<span class="cell-yes">✓</span> {render_inline(raw)}'
    return render_inline(raw)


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
        build_breadcrumb_schema([(cfg["app_name"], home_url), (loc["nav"]["compare"], this_url)]),
        build_software_schema(cfg, meta, lang),
        build_faq_schema(cmp_page["faqs"]),
    ]

    headers = "".join(f'<th scope="col">{esc(h)}</th>' for h in cmp_page["headers"])
    rows = "\n".join(
        "          <tr>"
        + "".join(
            f"<td>{render_table_cell(cell, is_featured=(col_idx == 1), semantic=(col_idx >= 1))}</td>"
            for col_idx, cell in enumerate(row)
        )
        + "</tr>"
        for row in cmp_page["rows"]
    )
    scenarios_html = "\n".join(
        f'        <article class="obs-card"><h3>{esc(s["title"])}</h3><p>{render_inline(s["body"])}</p></article>'
        for s in cmp_page["scenarios"]
    )
    faqs_html = "\n".join(
        f'        <article class="faq-item"><h3>{esc(item["q"])}</h3>{"".join(f"<p>{render_inline(p)}</p>" for p in item["a"])}</article>'
        for item in cmp_page["faqs"]
    )

    eb_matrix = "功能对比" if lang == "zh" else "MATRIX"
    eb_verdict = "选型建议" if lang == "zh" else "VERDICT"
    eb_faq = "常见问题" if lang == "zh" else "FAQ"

    head = render_head(
        cfg=cfg, meta=meta, lang=lang, rel_path=rel_path, en_rel="compare", zh_rel="zh/compare",
        title=cmp_page["title"], description=cmp_page["description"], json_ld_graph=graph,
    )

    return f"""\
{head}
<body>
{render_backdrop()}
{render_header(cfg, lang, rel_path, 'compare', counterpart_rel)}
<main id="main">
  <section class="hero-subpage">
    <div class="container">
      <nav class="breadcrumb" aria-label="Breadcrumb">
        <a href="{home_href}">{esc(cfg['app_name'])}</a><span>/</span><span>{esc(loc['nav']['compare'])}</span>
      </nav>
      <h1>{esc(cmp_page['h1'])}</h1>
      <p class="hero-lead">{render_inline(cmp_page['tldr'])}</p>
      <p class="hero-meta">{render_inline(cmp_page['tldr_note'])}</p>
    </div>
  </section>

  {render_divider()}

  <section class="section" aria-labelledby="matrix-heading">
    <div class="container">
      {render_eyebrow('01', eb_matrix)}
      <h2 class="split-h2" id="matrix-heading">{esc(cmp_page['matrix_title'])}</h2>
      <p class="section-lead" style="margin-bottom:24px;">{render_inline(cmp_page['matrix_lead'])}</p>
      <div class="table-wrap">
        <table class="compare-matrix">
          <thead><tr>{headers}</tr></thead>
          <tbody>
{rows}
          </tbody>
        </table>
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section" aria-labelledby="choose-heading">
    <div class="container">
      {render_eyebrow('02', eb_verdict)}
      <h2 class="split-h2" id="choose-heading">{esc(cmp_page['choose_title'])}</h2>
      <div class="card-grid-2">
{scenarios_html}
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section" aria-labelledby="compare-faq-heading">
    <div class="container">
      {render_eyebrow('03', eb_faq)}
      <h2 class="split-h2" id="compare-faq-heading">{esc(cmp_page['faq_title'])}</h2>
      <div class="faq-list">
{faqs_html}
      </div>
      <div class="cta-row">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{DOWNLOAD_SVG}<span>{esc(loc['cta_download'])} ({esc(meta['tag'])})</span></a>
        <button class="btn btn-secondary" type="button" data-open-brew>{TERMINAL_SVG}<span>{esc(loc['cta_brew'])}</span></button>
        <a class="btn btn-secondary" href="{home_href}">{esc(cmp_page['back_home'])}</a>
      </div>
    </div>
  </section>
</main>
{render_footer(cfg, meta, lang, rel_path)}
{render_brew_modal(cfg, meta, lang)}
{INTERACTIVE_JS}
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
        build_breadcrumb_schema([(cfg["app_name"], home_url), (loc["nav"]["faq"], this_url)]),
        build_software_schema(cfg, meta, lang),
        build_faq_schema(loc["faqs"]),
    ]

    faqs_html = "\n".join(
        f'        <article class="faq-item" id="{esc(item["id"])}"><h2>{esc(item["q"])}</h2>{"".join(f"<p>{render_inline(p)}</p>" for p in item["a"])}</article>'
        for item in loc["faqs"]
    )
    head = render_head(
        cfg=cfg, meta=meta, lang=lang, rel_path=rel_path, en_rel="faq", zh_rel="zh/faq",
        title=faq_page["title"], description=faq_page["description"], json_ld_graph=graph,
    )

    return f"""\
{head}
<body>
{render_backdrop()}
{render_header(cfg, lang, rel_path, 'faq', counterpart_rel)}
<main id="main">
  <section class="hero-subpage">
    <div class="container container-reading">
      <nav class="breadcrumb" aria-label="Breadcrumb">
        <a href="{home_href}">{esc(cfg['app_name'])}</a><span>/</span><span>{esc(loc['nav']['faq'])}</span>
      </nav>
      <h1>{esc(faq_page['h1'])}</h1>
      <p class="hero-lead">{render_inline(faq_page['lead'])}</p>
    </div>
  </section>

  <section class="section" style="padding-top:20px;">
    <div class="container container-reading">
      <div class="faq-list">
{faqs_html}
      </div>
      <div class="cta-row">
        <a class="btn btn-primary" href="{esc(repo_url)}/issues/new/choose">{esc(faq_page['issues_cta'])}</a>
        <a class="btn btn-secondary" href="{home_href}">{esc(faq_page['back_home'])}</a>
      </div>
    </div>
  </section>
</main>
{render_footer(cfg, meta, lang, rel_path)}
{render_brew_modal(cfg, meta, lang)}
{INTERACTIVE_JS}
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
        build_breadcrumb_schema([(cfg["app_name"], home_url), (guide["breadcrumb"], this_url)]),
        build_software_schema(cfg, meta, lang),
        build_howto_schema(guide["steps_title"], guide["description"], guide["steps"], f"{this_url}#steps", meta["min_macos"]),
        build_faq_schema(guide["faqs"]),
    ]

    eb_setup = "快速上手" if lang == "zh" else "SETUP"
    eb_cmp = "方案对比" if lang == "zh" else "COMPARISON"
    eb_details = "细节解析" if lang == "zh" else "DETAILS"
    eb_faq = "常见问题" if lang == "zh" else "FAQ"

    sections_html = "\n".join(
        f'        <article class="obs-card"><h3>{esc(sec["title"])}</h3>{"".join(f"<p>{render_inline(p)}</p>" for p in sec["paragraphs"])}</article>'
        for sec in guide["sections"]
    )
    steps_html = "\n".join(
        f"          <li><strong>{esc(s['title'])}</strong> — {render_inline(s['body'])}</li>"
        for s in guide["steps"]
    )
    table_block = ""
    if guide.get("table"):
        t = guide["table"]
        n_cols = len(t["headers"])
        tbl_cls = f"table-cols-{n_cols}" if n_cols in (2, 4, 5) else ""
        is_app_cmp = any(row and row[0].startswith(cfg["app_name"]) for row in t["rows"])
        ths = "".join(f'<th scope="col">{esc(h)}</th>' for h in t["headers"])
        trs = "\n".join(
            '            <tr' + (' class="highlight-row"' if (is_app_cmp and row and row[0].startswith(cfg["app_name"])) else '') + '>'
            + "".join(
                f"<td>{render_table_cell(c, is_featured=(is_app_cmp and bool(row) and row[0].startswith(cfg['app_name']) and ci >= 1), semantic=(is_app_cmp and ci >= 1))}</td>"
                for ci, c in enumerate(row)
            )
            + "</tr>"
            for row in t["rows"]
        )
        tbl_attr = f' class="{tbl_cls}"' if tbl_cls else ""
        table_block = f"""\
  {render_divider()}
  <section class="section" aria-labelledby="guide-table">
    <div class="container container-guide">
      {render_eyebrow('02', eb_cmp)}
      <h2 class="split-h2" id="guide-table">{esc(t['title'])}</h2>
      <div class="table-wrap">
        <table{tbl_attr}>
          <thead><tr>{ths}</tr></thead>
          <tbody>
{trs}
          </tbody>
        </table>
      </div>
    </div>
  </section>"""

    faqs_html = "\n".join(
        f'        <article class="faq-item"><h3>{esc(item["q"])}</h3>{"".join(f"<p>{render_inline(p)}</p>" for p in item["a"])}</article>'
        for item in guide["faqs"]
    )
    brew_cmd = "\n".join(cfg["brew_commands"])
    head = render_head(
        cfg=cfg, meta=meta, lang=lang, rel_path=rel_path, en_rel=en_rel, zh_rel=zh_rel,
        title=guide["title"], description=guide["description"], json_ld_graph=graph, og_type="article",
    )

    return f"""\
{head}
<body>
{render_backdrop()}
{render_header(cfg, lang, rel_path, 'guide', counterpart_rel)}
<main id="main">
  <section class="hero-subpage">
    <div class="container container-guide">
      <nav class="breadcrumb" aria-label="Breadcrumb">
        <a href="{home_href}">{esc(cfg['app_name'])}</a><span>/</span><span>{esc(guide['breadcrumb'])}</span>
      </nav>
      <h1>{esc(guide['h1'])}</h1>
      <p class="meta-row">
        <span>{esc(cfg['app_name'])} {esc(meta['tag'])}</span><span>·</span>
        <span>{esc(loc['footer']['updated'])} <time datetime="{esc(meta['date_modified'])}">{esc(meta['date_modified'])}</time></span><span>·</span>
        <span>macOS 13+ Universal</span>
      </p>
      <p class="hero-lead">{render_inline(guide['answer'])}</p>
      <p class="hero-meta">{render_inline(guide['answer_sub'])}</p>
      <div class="cta-row">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{DOWNLOAD_SVG}<span>{esc(loc['cta_download'])} ({esc(meta['tag'])})</span></a>
        <button class="btn btn-secondary" type="button" data-open-brew>{TERMINAL_SVG}<span>{esc(loc['cta_brew'])}</span></button>
        <a class="btn btn-secondary" href="{compare_href}">{esc(loc['nav']['compare'])}</a>
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section" id="steps" aria-labelledby="steps-heading">
    <div class="container container-guide">
      {render_eyebrow('01', eb_setup)}
      <h2 class="split-h2" id="steps-heading">{esc(guide['steps_title'])}</h2>
      <div class="obs-card">
        <ol class="steps-list" style="margin-top:0;">
{steps_html}
        </ol>
        <div class="code-block" style="margin-bottom:0;">
          <button class="copy-btn" type="button" data-copy="{esc(brew_cmd)}" data-copied="{esc(loc['copied'])}">{esc(loc['copy'])}</button>
          <pre><code>{esc(brew_cmd)}</code></pre>
        </div>
      </div>
    </div>
  </section>

{table_block}

  {render_divider()}

  <section class="section" aria-labelledby="deep-dive">
    <div class="container container-guide">
      {render_eyebrow('03', eb_details)}
      <h2 class="split-h2" id="deep-dive">{esc(guide['deep_dive_title'])}</h2>
      <div class="card-grid-2">
{sections_html}
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section" aria-labelledby="guide-faq">
    <div class="container container-guide">
      {render_eyebrow('04', eb_faq)}
      <h2 class="split-h2" id="guide-faq">{esc(guide['faq_title'])}</h2>
      <div class="faq-list">
{faqs_html}
      </div>
    </div>
  </section>
</main>
{render_footer(cfg, meta, lang, rel_path)}
{render_brew_modal(cfg, meta, lang)}
{INTERACTIVE_JS}
</body>
</html>
"""


def render_changelog_page(cfg: dict[str, Any], meta: dict[str, str], lang: str, releases: list[dict[str, Any]]) -> str:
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
        build_breadcrumb_schema([(cfg["app_name"], home_url), (loc["nav"]["changelog"], this_url)]),
        build_software_schema(cfg, meta, lang),
    ]

    items_html = []
    for rel in releases:
        bullets = "\n".join(f"            <li>{render_inline(n)}</li>" for n in rel[lang])
        rel_url = f"{repo_url}/releases/tag/{rel['tag']}"
        items_html.append(
            f"""\
        <article class="release-item" id="{esc(rel['tag'])}">
          <div class="release-head">
            <h2><a href="{esc(rel_url)}">{esc(cfg['app_name'])} {esc(rel['tag'])}</a></h2>
            <span class="release-date"><time datetime="{esc(rel['date'])}">{esc(rel['date'])}</time></span>
          </div>
          <ul>
{bullets}
          </ul>
        </article>"""
        )

    head = render_head(
        cfg=cfg, meta=meta, lang=lang, rel_path=rel_path, en_rel="changelog", zh_rel="zh/changelog",
        title=ch_copy["title"], description=ch_copy["description"], json_ld_graph=graph,
    )

    return f"""\
{head}
<body>
{render_backdrop()}
{render_header(cfg, lang, rel_path, 'changelog', counterpart_rel)}
<main id="main">
  <section class="hero-subpage">
    <div class="container container-reading">
      <nav class="breadcrumb" aria-label="Breadcrumb">
        <a href="{home_href}">{esc(cfg['app_name'])}</a><span>/</span><span>{esc(loc['nav']['changelog'])}</span>
      </nav>
      <h1>{esc(ch_copy['h1'])}</h1>
      <p class="hero-lead">{render_inline(ch_copy['lead'])}</p>
      <div class="cta-row">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{DOWNLOAD_SVG}<span>{esc(loc['cta_download'])} ({esc(meta['tag'])})</span></a>
        <a class="btn btn-secondary" href="{prefix}feed.xml">{esc(ch_copy['atom_cta'])}</a>
        <a class="btn btn-secondary" href="{esc(repo_url)}/releases">{GITHUB_SVG}<span>Releases</span></a>
      </div>
    </div>
  </section>

  <section class="section" style="padding-top:20px;">
    <div class="container container-reading">
      <div class="release-list">
{chr(10).join(items_html)}
      </div>
    </div>
  </section>
</main>
{render_footer(cfg, meta, lang, rel_path)}
{render_brew_modal(cfg, meta, lang)}
{INTERACTIVE_JS}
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
  <meta name="theme-color" content="#06080e">
  <link rel="icon" type="image/png" href="{esc(base_url)}/assets/app-icon.png">
  <link rel="stylesheet" href="{esc(base_url)}/style.css">
</head>
<body>
{render_backdrop()}
<main class="container" style="padding:120px 24px; max-width:680px;">
  <h1 style="font-size:48px; margin-bottom:14px;">404</h1>
  <p class="section-lead">The page you requested does not exist. Return to {esc(cfg['app_name'])} ({esc(meta['tag'])}).</p>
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
        "Googlebot", "Bingbot", "Applebot", "Applebot-Extended",
        "GPTBot", "OAI-SearchBot", "ChatGPT-User",
        "PerplexityBot", "Perplexity-User",
        "ClaudeBot", "Claude-SearchBot", "Claude-User", "anthropic-ai",
        "Google-Extended", "DuckAssistBot", "Meta-ExternalAgent", "Baiduspider", "Bytespider",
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
            "background_color": "#06080e",
            "theme_color": "#06080e",
            "icons": [{"src": "assets/app-icon.png", "sizes": "512x512", "type": "image/png"}],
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

- [Official Website (English)]({base_url}/) ([Markdown]({base_url}/index.md)): Overview, live interactive simulator, verified specs, installation, and FAQ
- [Official Website (简体中文)]({base_url}/zh/) ([Markdown]({base_url}/zh/index.md)): 中文官网主页、实时交互演示、安装与常见问题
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
    zh_guides = "\n\n".join(f"### {g['h1']}\n\n{strip_md(g['answer'])}" for g in zh["guides"])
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
        "index.html", "zh/index.html",
        "compare/index.html", "zh/compare/index.html",
        "faq/index.html", "zh/faq/index.html",
        "changelog/index.html", "zh/changelog/index.html",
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

    feed_path = out_dir / "feed.xml"
    if not feed_path.exists():
        errors.append("Missing feed.xml")
    else:
        try:
            ftree = ET.parse(feed_path)
            if not ftree.findall("{http://www.w3.org/2005/Atom}entry"):
                errors.append("feed.xml has 0 Atom <entry> items")
        except ET.ParseError as exc:
            errors.append(f"feed.xml invalid XML: {exc}")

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

    if meta["tag"] not in (out_dir / "llms.txt").read_text(encoding="utf-8"):
        errors.append(f"llms.txt missing current release tag {meta['tag']}")

    return errors


def main() -> int:
    ap = argparse.ArgumentParser(description="Build bilingual GEO/SEO static site from SSOT metadata.")
    ap.add_argument("--out", default="_site", help="Output directory (default: _site)")
    ap.add_argument("--sync-root", action="store_true", help="Also write llms.txt and llms-full.txt to repo root")
    ap.add_argument("--check", action="store_true", help="Run static SEO/GEO/link validation after building")
    args = ap.parse_args()

    root = Path(__file__).resolve().parent.parent
    raw_cfg = json.loads((root / "site" / "content.json").read_text(encoding="utf-8"))
    meta = load_live_meta(root, raw_cfg)
    cfg = interpolate(raw_cfg, meta)
    releases = parse_changelog(root, max_items=10)

    out_dir = Path(args.out)
    if not out_dir.is_absolute():
        out_dir = root / out_dir

    if out_dir.exists():
        shutil.rmtree(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    shutil.copytree(root / "docs" / "assets", out_dir / "assets")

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
