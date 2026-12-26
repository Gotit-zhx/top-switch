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
import hashlib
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
  --fg0: #f8faff;
  --fg1: rgba(232, 239, 255, 0.74);
  --fg2: rgba(204, 217, 244, 0.54);
  --fg3: rgba(188, 204, 236, 0.40);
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
  --accent-grad-flow: linear-gradient(110deg, #ffffff 0%, #9ad6ff 26%, #3b9eff 50%, #cceaff 74%, #ffffff 100%);
  --ease-expo: cubic-bezier(0.16, 1, 0.3, 1);
  --ease-spring: cubic-bezier(0.34, 1.42, 0.64, 1);
  --ease-swift: cubic-bezier(0.22, 1, 0.36, 1);
  /* SSOT Modular Typographic Scale (Clear 7-tier Primary -> Secondary hierarchy) */
  --text-hero: clamp(2.85rem, 5.8vw, 76px);
  --text-h1: clamp(2.15rem, 4.4vw, 54px);
  --text-h2: clamp(2.05rem, 4.1vw, 48px);
  --text-h2-sub: clamp(1.65rem, 2.9vw, 34px);
  --text-h2-quiet: clamp(1.42rem, 2.2vw, 25px);
  --text-stat: clamp(2.5rem, 4.1vw, 52px);
  --text-lead: clamp(17.5px, 1.7vw, 20px);
  --text-section-lead: 17.5px;
  --text-h3-xl: clamp(1.6rem, 2.5vw, 30px);
  --text-h3-lg: clamp(1.35rem, 2.0vw, 24px);
  --text-h3-md: 19px;
  --text-body: 15.5px;
  --text-body-sm: 14.5px;
  --text-caption: 13px;
  --text-micro: 11.5px;
}

html[lang="zh-Hans"] {
  --text-hero: clamp(2.55rem, 5.2vw, 70px);
  --text-h1: clamp(1.95rem, 3.8vw, 46px);
  --text-h2: clamp(1.85rem, 3.5vw, 42px);
  --text-h2-sub: clamp(1.5rem, 2.6vw, 30px);
  --text-h2-quiet: clamp(1.32rem, 2.0vw, 23px);
  --text-stat: clamp(2.3rem, 3.7vw, 46px);
  --text-lead: clamp(16.5px, 1.55vw, 18.5px);
  --text-section-lead: 16.5px;
  --text-h3-xl: clamp(1.45rem, 2.2vw, 27px);
  --text-h3-lg: clamp(1.25rem, 1.8vw, 22px);
  --text-h3-md: 18px;
  --text-body: 15.5px;
  --text-body-sm: 14.5px;
  --text-caption: 13px;
  --text-micro: 12px;
}

html[data-app="top-switch"] {
  --accent: #38bdf8;
  --accent-bright: #8eeeff;
  --accent-grad: linear-gradient(112deg, #ffffff 0%, #86ecff 48%, #818cf8 100%);
  --accent-grad-flow: linear-gradient(110deg, #ffffff 0%, #86ecff 26%, #818cf8 50%, #bef4ff 74%, #ffffff 100%);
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
  font-size: var(--text-body);
  font-weight: 400;
  line-height: 1.68;
  letter-spacing: -0.006em;
  overflow-x: hidden;
  -webkit-font-smoothing: antialiased;
  -moz-osx-font-smoothing: grayscale;
  text-rendering: optimizeLegibility;
}

html[lang="zh-Hans"] body {
  font-size: var(--text-body);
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
html[lang="zh-Hans"] .site-footer,
html[lang="zh-Hans"] .modal-kicker,
html[lang="zh-Hans"] .modal-foot,
html[lang="zh-Hans"] .modal-dmg-link {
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
  inset: -4%;
  background:
    radial-gradient(66% 42% at 50% 82%, rgba(28, 124, 255, 0.20), transparent 70%),
    radial-gradient(52% 34% at 50% 6%, rgba(80, 165, 255, 0.11), transparent 65%);
  animation: auroraBreathe 16s ease-in-out infinite alternate;
  will-change: transform, opacity;
}

/* TopSwitch signature: luminous glacier-indigo curtain anchored high (echoing Top Menu Bar) */
html[data-app="top-switch"] .edge-aurora {
  background:
    radial-gradient(74% 38% at 50% -2%, rgba(56, 189, 248, 0.24), rgba(99, 102, 241, 0.08) 52%, transparent 76%),
    radial-gradient(48% 30% at 50% 58%, rgba(56, 189, 248, 0.08), transparent 72%);
}

@keyframes auroraBreathe {
  0% { transform: translate3d(0, 0, 0) scale(1); opacity: 0.90; }
  100% { transform: translate3d(0, -10px, 0) scale(1.035); opacity: 1; }
}

@keyframes typeRise {
  0% {
    opacity: 0;
    transform: translate3d(0, 16px, 0) scale(0.988);
    filter: blur(5px);
  }
  100% {
    opacity: 1;
    transform: translate3d(0, 0, 0) scale(1);
    filter: blur(0);
  }
}

@keyframes iconPop {
  0% {
    opacity: 0;
    transform: translate3d(0, 10px, 0) scale(0.86);
  }
  100% {
    opacity: 1;
    transform: translate3d(0, 0, 0) scale(1);
  }
}

@keyframes stageRise {
  0% {
    opacity: 0;
    transform: translate3d(0, 24px, 0) scale(0.982);
  }
  100% {
    opacity: 1;
    transform: translate3d(0, 0, 0) scale(1);
  }
}

@keyframes accentFlow {
  0% { background-position: 0% 50%; }
  100% { background-position: 200% 50%; }
}

@keyframes auraPulse {
  0%, 100% { opacity: 0.72; transform: scale(0.96); }
  50% { opacity: 1; transform: scale(1.08); }
}

@keyframes glintSweep {
  0% { transform: translateX(-140%) skewX(-24deg); opacity: 0; }
  20% { opacity: 1; }
  100% { transform: translateX(260%) skewX(-24deg); opacity: 0; }
}

@keyframes statusSwap {
  0% { opacity: 0.25; transform: translate3d(0, 4px, 0); }
  100% { opacity: 1; transform: translate3d(0, 0, 0); }
}

@keyframes dotPing {
  0% { transform: scale(1); box-shadow: 0 0 0 0 var(--accent-bright); }
  55% { transform: scale(1.38); box-shadow: 0 0 0 7px rgba(126, 200, 255, 0); }
  100% { transform: scale(1); box-shadow: 0 0 10px var(--accent); }
}

@keyframes dockBounce {
  0% { transform: translateY(-5px) scale(1.08); }
  28% { transform: translateY(1px) scale(0.92); }
  66% { transform: translateY(-9px) scale(1.09); }
  100% { transform: translateY(-5px) scale(1.08); }
}

@keyframes barSweepRight {
  0% { transform: translateX(-100%); opacity: 0; }
  30% { opacity: 0.95; }
  100% { transform: translateX(120%); opacity: 0; }
}

@keyframes barSweepLeft {
  0% { transform: translateX(100%); opacity: 0; }
  30% { opacity: 0.95; }
  100% { transform: translateX(-120%); opacity: 0; }
}

@keyframes edgeBumpLeft {
  0%, 100% { margin-left: 0; }
  35% { margin-left: 14px; }
}

@keyframes edgeBumpRight {
  0%, 100% { margin-left: 0; }
  35% { margin-left: -14px; }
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

/* Clear the sticky 58px menu bar on every anchor jump (#install, #features, FAQ items, releases) */
[id] { scroll-margin-top: 84px; }
#install { scroll-margin-top: 112px; }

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

/* Progressive scroll-reveal & typographic cascade choreography (always visible without JS) */
.js-reveal [data-reveal] {
  transition: opacity 0.68s var(--ease-expo), transform 0.68s var(--ease-expo);
}
.js-reveal [data-reveal]:not(.is-visible) {
  opacity: 0;
  transform: translate3d(0, 20px, 0);
}

.js-reveal [data-reveal] .section-intro .topic-badge,
.js-reveal [data-reveal] .eyebrow,
.js-reveal [data-reveal] .secondary-eyebrow {
  transition: opacity 0.55s var(--ease-expo), transform 0.55s var(--ease-expo);
}
.js-reveal [data-reveal]:not(.is-visible) .section-intro .topic-badge,
.js-reveal [data-reveal]:not(.is-visible) .eyebrow,
.js-reveal [data-reveal]:not(.is-visible) .secondary-eyebrow {
  opacity: 0;
  transform: translate3d(0, 10px, 0);
}
.js-reveal [data-reveal] .section-intro h2,
.js-reveal [data-reveal] .split-h2,
.js-reveal [data-reveal] .secondary-h2 {
  transition: opacity 0.65s var(--ease-expo) 0.06s, transform 0.65s var(--ease-expo) 0.06s, filter 0.65s var(--ease-expo) 0.06s;
}
.js-reveal [data-reveal]:not(.is-visible) .section-intro h2,
.js-reveal [data-reveal]:not(.is-visible) .split-h2,
.js-reveal [data-reveal]:not(.is-visible) .secondary-h2 {
  opacity: 0;
  transform: translate3d(0, 14px, 0);
  filter: blur(4px);
}
.js-reveal [data-reveal] .section-intro .section-lead,
.js-reveal [data-reveal] > .container > .section-lead {
  transition: opacity 0.62s var(--ease-expo) 0.13s, transform 0.62s var(--ease-expo) 0.13s;
}
.js-reveal [data-reveal]:not(.is-visible) .section-intro .section-lead,
.js-reveal [data-reveal]:not(.is-visible) > .container > .section-lead {
  opacity: 0;
  transform: translate3d(0, 12px, 0);
}
.js-reveal [data-reveal] .eyebrow-rule {
  transform-origin: left center;
  transition: transform 0.58s var(--ease-expo) 0.12s;
}
.js-reveal [data-reveal]:not(.is-visible) .eyebrow-rule {
  transform: scaleX(0);
}

/* Staggered children reveal inside cards, bento, trust strip, explore & release lists */
:where(.js-reveal [data-reveal] [data-stagger] > *) {
  transition:
    opacity 0.6s var(--ease-expo),
    transform 0.56s var(--ease-expo),
    border-color 0.24s ease,
    background-color 0.22s ease,
    box-shadow 0.28s ease;
}
.js-reveal [data-reveal]:not(.is-visible) [data-stagger] > * {
  opacity: 0;
  transform: translate3d(0, 16px, 0) scale(0.985);
}
:where(.js-reveal [data-reveal].is-visible [data-stagger] > :nth-child(2)) { transition-delay: 0.065s, 0.065s, 0s, 0s, 0s; }
:where(.js-reveal [data-reveal].is-visible [data-stagger] > :nth-child(3)) { transition-delay: 0.13s, 0.13s, 0s, 0s, 0s; }
:where(.js-reveal [data-reveal].is-visible [data-stagger] > :nth-child(4)) { transition-delay: 0.195s, 0.195s, 0s, 0s, 0s; }
:where(.js-reveal [data-reveal].is-visible [data-stagger] > :nth-child(5)) { transition-delay: 0.25s, 0.25s, 0s, 0s, 0s; }
:where(.js-reveal [data-reveal].is-visible [data-stagger] > :nth-child(n+6)) { transition-delay: 0.30s, 0.30s, 0s, 0s, 0s; }
:where(.js-reveal [data-reveal].is-visible [data-stagger] > *:hover) {
  transition-delay: 0s;
  transition-duration: 0.26s;
}

/* Subtle inline arrow glide for editorial links, tiles, pills, ghost links */
.arrow-glyph {
  display: inline-block;
  transition: transform 0.24s var(--ease-spring);
}
.explore-tile:hover .arrow-glyph,
.card-link:hover .arrow-glyph,
.companion-pill:hover .arrow-glyph {
  transform: translateX(4px);
}
.btn-ghost-link:hover .arrow-glyph {
  transform: translate(2px, -2px);
}

/* ==========================================================================
   NATIVE-INSPIRED FULL-WIDTH TRANSLUCENT MACOS MENU BAR HEADER
   ========================================================================== */
.site-header {
  position: sticky;
  top: 0;
  z-index: 60;
  background: rgba(6, 8, 14, 0.70);
  backdrop-filter: blur(24px) saturate(180%);
  -webkit-backdrop-filter: blur(24px) saturate(180%);
  border-bottom: 1px solid rgba(255, 255, 255, 0.075);
  transition: background-color 0.26s ease, border-color 0.26s ease, box-shadow 0.26s ease;
}
.site-header.is-scrolled {
  background: rgba(6, 8, 14, 0.86);
  border-bottom-color: rgba(255, 255, 255, 0.12);
  box-shadow: 0 12px 36px -18px rgba(0, 0, 0, 0.85);
}
.scroll-progress {
  position: absolute;
  left: 0;
  right: 0;
  bottom: -1px;
  height: 1.5px;
  background: linear-gradient(90deg, var(--accent) 0%, var(--accent-bright) 68%, rgba(255, 255, 255, 0.92) 100%);
  transform: scaleX(0);
  transform-origin: left center;
  opacity: 0;
  pointer-events: none;
  transition: opacity 0.24s ease;
  will-change: transform;
}
.site-header.is-scrolled .scroll-progress {
  opacity: 0.9;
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
  transition: transform 0.3s var(--ease-spring), box-shadow 0.26s ease;
}
.brand:hover img {
  transform: scale(1.07) rotate(-3deg);
  box-shadow: 0 6px 20px var(--accent-glow);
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
  transition: color 0.16s ease, background-color 0.16s ease, transform 0.16s var(--ease-swift);
}
.nav-link:hover,
.nav-link[aria-current="page"] {
  color: #ffffff;
  background: rgba(255, 255, 255, 0.065);
}
.nav-link:active { transform: scale(0.96); }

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
  transition: background-color 0.16s ease, border-color 0.16s ease, transform 0.18s var(--ease-spring), box-shadow 0.2s ease;
}
.nav-dl:hover {
  background: rgba(255, 255, 255, 0.18);
  border-color: rgba(255, 255, 255, 0.30);
  transform: translateY(-1px);
  box-shadow: 0 8px 22px -8px var(--accent-glow);
}
.nav-dl:active { transform: translateY(0) scale(0.96); }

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
  animation: iconPop 0.6s var(--ease-spring) both;
}
.hero-icon-wrap::before {
  content: "";
  position: absolute;
  inset: -14px;
  border-radius: 28px;
  background: radial-gradient(circle, var(--accent-glow), transparent 72%);
  filter: blur(16px);
  pointer-events: none;
  animation: auraPulse 6.5s ease-in-out infinite;
}
.hero-app-icon {
  position: relative;
  width: 56px;
  height: 56px;
  border-radius: 14px;
  box-shadow: 0 14px 36px -8px rgba(0, 100, 255, 0.50), 0 0 0 1px rgba(255, 255, 255, 0.18);
  transition: transform 0.34s var(--ease-spring), box-shadow 0.3s ease;
}
.hero-icon-wrap:hover .hero-app-icon {
  transform: translateY(-2px) scale(1.05);
  box-shadow: 0 20px 44px -8px rgba(47, 142, 255, 0.62), 0 0 0 1px rgba(255, 255, 255, 0.28);
}

.hero-eyebrow-pill {
  position: relative;
  overflow: hidden;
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
  animation: typeRise 0.56s var(--ease-expo) 0.05s both;
  transition: border-color 0.22s ease, background-color 0.22s ease;
}
.hero-eyebrow-pill::after {
  content: "";
  position: absolute;
  inset: 0;
  width: 42%;
  background: linear-gradient(90deg, transparent, rgba(255, 255, 255, 0.22), transparent);
  pointer-events: none;
  animation: glintSweep 1.3s var(--ease-expo) 0.75s 1 both;
}
.hero-eyebrow-pill:hover {
  border-color: rgba(126, 200, 255, 0.28);
  background: rgba(255, 255, 255, 0.07);
}

.hero-title {
  margin: 0 auto;
  font-family: var(--font-display);
  font-size: var(--text-hero);
  font-weight: 800;
  line-height: 1.05;
  letter-spacing: -0.042em;
  color: #ffffff;
  max-width: 980px;
  text-wrap: balance;
}

.hero-line {
  display: block;
  animation: typeRise 0.68s var(--ease-expo) calc(0.09s + var(--d, 0) * 0.1s) both;
}

html[lang="zh-Hans"] .hero-title {
  font-weight: 700;
  line-height: 1.14;
  letter-spacing: -0.028em;
}

.hero-accent {
  display: inline-block;
  background: var(--accent-grad-flow);
  background-size: 220% 100%;
  -webkit-background-clip: text;
  background-clip: text;
  -webkit-text-fill-color: transparent;
  animation: accentFlow 9s linear infinite;
  filter: drop-shadow(0 6px 26px var(--accent-soft));
}

.hero-subpage .breadcrumb {
  animation: typeRise 0.48s var(--ease-expo) 0.02s both;
}
.hero-subpage h1 {
  margin: 0 0 18px;
  font-family: var(--font-display);
  font-size: var(--text-h1);
  font-weight: 700;
  line-height: 1.08;
  letter-spacing: -0.035em;
  color: #ffffff;
  max-width: 860px;
  text-wrap: balance;
  animation: typeRise 0.64s var(--ease-expo) 0.07s both;
}
html[lang="zh-Hans"] .hero-subpage h1 {
  line-height: 1.18;
  letter-spacing: -0.022em;
}
.hero-subpage .meta-row {
  animation: typeRise 0.56s var(--ease-expo) 0.14s both;
}

.hero-lead {
  margin: 22px auto 0;
  max-width: 600px;
  font-size: var(--text-lead);
  font-weight: 400;
  line-height: 1.62;
  letter-spacing: -0.01em;
  color: var(--fg1);
  text-wrap: pretty;
  animation: typeRise 0.64s var(--ease-expo) 0.24s both;
}
html[lang="zh-Hans"] .hero-lead {
  max-width: 640px;
  line-height: 1.72;
  letter-spacing: 0.005em;
}
.hero-subpage .hero-lead {
  margin-left: 0;
  margin-right: 0;
  max-width: 680px;
  animation-delay: 0.18s;
}
.hero-lead strong { color: #ffffff; font-weight: 600; }

.cta-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: center;
  gap: 12px;
  margin-top: 30px;
}
.hero .cta-row { animation: typeRise 0.6s var(--ease-expo) 0.30s both; }
.hero-subpage .cta-row { animation: typeRise 0.58s var(--ease-expo) 0.26s both; }
.hero-subpage .cta-row,
.section .cta-row { justify-content: flex-start; }

/* Apple-inspired full-pill buttons with specular hover glint & tactile spring */
.btn {
  position: relative;
  overflow: hidden;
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
  transition: transform 0.22s var(--ease-spring), background-color 0.18s ease, border-color 0.18s ease, box-shadow 0.24s ease, color 0.16s ease;
}
.btn svg {
  transition: transform 0.24s var(--ease-spring);
}
.btn:hover { transform: translateY(-2px); }
.btn:active { transform: translateY(0) scale(0.97); }

.btn-primary {
  background: #ffffff;
  color: #06080e;
  box-shadow:
    0 1px 0 rgba(255, 255, 255, 1) inset,
    0 14px 38px -8px var(--accent-glow),
    0 14px 32px -12px rgba(0, 0, 0, 0.85);
}
.btn-primary::after {
  content: "";
  position: absolute;
  inset: 0;
  width: 45%;
  background: linear-gradient(90deg, transparent, rgba(47, 142, 255, 0.24), transparent);
  transform: translateX(-160%) skewX(-24deg);
  pointer-events: none;
}
.btn-primary:hover::after {
  animation: glintSweep 0.85s var(--ease-expo) forwards;
}
.btn-primary:hover {
  color: #000000;
  background: #f4f8ff;
  box-shadow:
    0 1px 0 rgba(255, 255, 255, 1) inset,
    0 18px 46px -6px rgba(60, 160, 255, 0.48),
    0 18px 40px -12px rgba(0, 0, 0, 0.90);
}
.btn-primary:hover svg { transform: translateY(1.5px); }

.btn-secondary {
  background: rgba(255, 255, 255, 0.06);
  border-color: rgba(255, 255, 255, 0.13);
  color: rgba(245, 248, 255, 0.90);
  backdrop-filter: blur(14px);
}
.btn-secondary:hover {
  background: rgba(255, 255, 255, 0.11);
  border-color: rgba(255, 255, 255, 0.28);
  color: #ffffff;
  box-shadow: 0 12px 30px -14px var(--accent-glow);
}
.btn-secondary:hover svg { transform: scale(1.08); }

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
  transition: color 0.18s ease, background-color 0.18s ease, transform 0.2s var(--ease-swift);
}
.btn-ghost-link:hover {
  color: #ffffff;
  background: rgba(255, 255, 255, 0.06);
}
.btn-ghost-link:active { transform: scale(0.97); }

.hero-meta {
  margin: 16px 0 0;
  font-family: var(--font-mono);
  font-size: 12px;
  font-variant-numeric: tabular-nums;
  color: var(--fg2);
  letter-spacing: 0.015em;
  animation: typeRise 0.56s var(--ease-expo) 0.36s both;
}
.hero-subpage .hero-meta { animation-delay: 0.22s; }

/* ==========================================================================
   INTEGRATED MACBOOK PRO NATIVE-PROPORTION INTERACTIVE DISPLAY STAGE
   ========================================================================== */
.stage-outer {
  position: relative;
  max-width: 900px;
  margin: 46px auto 0;
  text-align: left;
  animation: stageRise 0.8s var(--ease-expo) 0.32s both;
}

.stage-glow {
  position: absolute;
  inset: -20px 36px -34px;
  border-radius: 40px;
  background: radial-gradient(64% 58% at 50% 85%, var(--accent-glow), transparent 72%);
  filter: blur(42px);
  pointer-events: none;
  z-index: 0;
  animation: auraPulse 8.5s ease-in-out infinite;
}
html[data-app="top-switch"] .stage-glow {
  background: radial-gradient(68% 54% at 50% 10%, var(--accent-glow), transparent 72%);
}

/* Native macOS Segmented Mode Switcher with fluid spring glass indicator */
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
.stage-tab-indicator {
  position: absolute;
  left: 0;
  top: 0;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.15);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.22), 0 4px 16px rgba(0, 0, 0, 0.38);
  pointer-events: none;
  z-index: 0;
  opacity: 0;
  transition: transform 0.38s var(--ease-spring), width 0.38s var(--ease-spring), height 0.26s var(--ease-swift), opacity 0.18s ease;
  will-change: transform, width;
}
.stage-tab-indicator.is-ready { opacity: 1; }

.stage-tab {
  position: relative;
  z-index: 1;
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
  transition: background-color 0.18s ease, color 0.18s ease, box-shadow 0.18s ease, transform 0.16s var(--ease-swift);
}
.stage-tab:hover { color: #ffffff; }
.stage-tab:active { transform: scale(0.96); }
.stage-tab.is-active {
  background: rgba(255, 255, 255, 0.14);
  color: #ffffff;
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.18), 0 4px 14px rgba(0, 0, 0, 0.35);
}
.stage-tabs.has-indicator .stage-tab.is-active {
  background: transparent;
  box-shadow: none;
}

/* Photorealistic MacBook Pro Liquid Retina XDR Display Housing (1512:982 native ratio) */
.mac-display {
  position: relative;
  z-index: 1;
  border-radius: 24px;
  overflow: hidden;
  padding: 10px 10px 0;
  background: linear-gradient(180deg, #101522 0%, #090c15 100%);
  border: 1px solid rgba(255, 255, 255, 0.14);
  box-shadow:
    0 1px 0 rgba(255, 255, 255, 0.20) inset,
    0 44px 110px -24px rgba(0, 0, 0, 0.94);
}
.mac-viewport {
  position: relative;
  display: flex;
  flex-direction: column;
  width: 100%;
  aspect-ratio: 1512 / 982;
  border-radius: 15px 15px 4px 4px;
  overflow: hidden;
  background: #070b15;
  border: 1px solid rgba(255, 255, 255, 0.08);
  border-bottom: 0;
}

/* Authentic MacBook Pro Top Menu Bar + Subtle Camera Notch */
.mac-menubar {
  position: relative;
  flex-shrink: 0;
  display: flex;
  align-items: center;
  justify-content: space-between;
  height: 32px;
  padding: 0 16px;
  background: rgba(12, 16, 28, 0.84);
  backdrop-filter: blur(20px);
  border-bottom: 1px solid rgba(255, 255, 255, 0.08);
  font-size: 12px;
  font-weight: 500;
  color: rgba(255, 255, 255, 0.86);
  user-select: none;
  transition: background-color 0.18s ease, border-color 0.18s ease, box-shadow 0.18s ease;
}
.mac-notch {
  position: absolute;
  top: 0;
  left: 50%;
  transform: translateX(-50%);
  width: 106px;
  height: 20px;
  border-radius: 0 0 10px 10px;
  background: #05070d;
  box-shadow: inset 0 -1px 0 rgba(255, 255, 255, 0.08);
  pointer-events: none;
  z-index: 3;
}
.mac-notch::after {
  content: "";
  position: absolute;
  top: 6px;
  left: 50%;
  transform: translateX(-50%);
  width: 5px;
  height: 5px;
  border-radius: 50%;
  background: radial-gradient(circle at 35% 35%, #243b6b, #0c1222 72%);
  box-shadow: 0 0 0 1px rgba(255, 255, 255, 0.08);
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
  overflow: hidden;
  cursor: ns-resize;
  background: linear-gradient(90deg, rgba(56, 189, 248, 0.16), rgba(99, 102, 241, 0.14), rgba(56, 189, 248, 0.16));
  border-bottom-color: rgba(126, 218, 255, 0.44);
  box-shadow: 0 4px 28px -4px rgba(56, 189, 248, 0.32);
}
.mac-menubar-live::after {
  content: "";
  position: absolute;
  inset: 0;
  width: 55%;
  background: linear-gradient(90deg, transparent, rgba(160, 236, 255, 0.42), transparent);
  opacity: 0;
  pointer-events: none;
}
.mac-menubar-live.is-sweep-right::after {
  animation: barSweepRight 0.48s var(--ease-expo) forwards;
}
.mac-menubar-live.is-sweep-left::after {
  animation: barSweepLeft 0.48s var(--ease-expo) forwards;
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
  transition: background-color 0.2s ease, border-color 0.2s ease, transform 0.24s var(--ease-spring);
}
.mac-menubar-live:hover .menubar-cue-pill {
  background: rgba(56, 189, 248, 0.28);
  border-color: rgba(176, 242, 255, 0.68);
}

/* Rich macOS Abstract Sequoia Dark Wallpaper Canvas (fills 16:10 active area below menu bar) */
.mac-screen {
  position: relative;
  flex: 1;
  min-height: 0;
  padding: 26px 32px 14px;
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
  min-height: 0;
  width: 100%;
  max-width: 780px;
  margin: 0 auto;
}

.mac-win {
  position: absolute;
  border-radius: 14px;
  background: linear-gradient(180deg, rgba(30, 36, 52, 0.90), rgba(18, 22, 34, 0.94));
  backdrop-filter: blur(22px);
  border: 1px solid rgba(255, 255, 255, 0.16);
  box-shadow: 0 26px 56px rgba(0, 0, 0, 0.58), inset 0 1px 0 rgba(255, 255, 255, 0.12);
  padding: 14px 16px;
  display: flex;
  flex-direction: column;
  transition: transform 0.44s var(--ease-expo), opacity 0.30s ease, filter 0.32s ease;
  will-change: transform, opacity;
}
.mac-win.w-back { left: 16px; top: 12px; width: 58%; height: 62%; z-index: 2; }
.mac-win.w-front { right: 16px; top: 19%; width: 60%; height: 64%; z-index: 3; }
.mac-win.w-back.is-hidden,
.mac-win.w-back.is-minimized { transition-delay: 0.045s; }
.mac-win.w-manual {
  left: 50%;
  transform: translate3d(-50%, 14px, 0) scale(0.96);
  bottom: 12px;
  width: min(460px, 92%);
  height: 40px;
  z-index: 1;
  background: rgba(12, 18, 30, 0.80);
  border: 1px dashed rgba(52, 211, 153, 0.42);
  box-shadow: none;
  display: flex;
  flex-direction: row;
  align-items: center;
  justify-content: space-between;
  padding: 0 15px;
  opacity: 0;
  visibility: hidden;
  pointer-events: none;
  transition: opacity 0.34s var(--ease-expo), transform 0.38s var(--ease-spring), visibility 0.34s;
}
.mac-win.w-manual.is-shown {
  opacity: 1;
  visibility: visible;
  transform: translate3d(-50%, 0, 0) scale(1);
}

.mac-win.is-hidden {
  opacity: 0;
  transform: translate3d(0, 10px, 0) scale(0.91);
  filter: blur(4px);
  pointer-events: none;
}
.mac-win.is-minimized {
  opacity: 0;
  transform: translate3d(0, 210px, 0) scale(0.18, 0.24);
  filter: blur(2px);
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
  gap: 10px;
  align-content: start;
}
.win-body-split {
  flex: 1;
  display: grid;
  grid-template-columns: 78px 1fr;
  gap: 14px;
  min-height: 0;
}
.win-sidebar {
  border-radius: 9px;
  background: rgba(255, 255, 255, 0.04);
  border: 1px solid rgba(255, 255, 255, 0.06);
  padding: 10px 8px;
  display: grid;
  gap: 8px;
  align-content: start;
}
.win-canvas {
  border-radius: 9px;
  background: rgba(255, 255, 255, 0.03);
  border: 1px solid rgba(255, 255, 255, 0.06);
  padding: 14px;
  display: grid;
  gap: 10px;
  align-content: start;
}
.win-line {
  height: 7px;
  border-radius: 99px;
  background: rgba(255, 255, 255, 0.11);
}
.win-line.w70 { width: 72%; }
.win-line.w45 { width: 46%; opacity: 0.65; }
.win-line.w85 { width: 86%; opacity: 0.85; }
.win-line.accent { width: 34%; height: 8px; background: rgba(126, 200, 255, 0.34); }
.win-pill-ok {
  font-family: var(--font-mono);
  font-size: 10.5px;
  color: var(--emerald);
}

/* Mission Control Interactive Mode Layer (DockFlip exclusive killer demo) */
.mc-layer {
  position: absolute;
  inset: 0;
  display: flex;
  flex-direction: column;
  justify-content: center;
  gap: 24px;
  padding: 24px 32px 30px;
  background: rgba(7, 10, 20, 0.76);
  backdrop-filter: blur(18px);
  z-index: 6;
  opacity: 0;
  visibility: hidden;
  pointer-events: none;
  transform: scale(1.04);
  transition: opacity 0.32s var(--ease-expo), transform 0.38s var(--ease-expo), visibility 0.32s;
}
.mc-layer.is-open {
  opacity: 1;
  visibility: visible;
  pointer-events: auto;
  transform: scale(1);
}
.mc-layer .mc-card {
  opacity: 0;
  transform: translate3d(0, 14px, 0) scale(0.94);
}
.mc-layer.is-open .mc-card:not(.is-closed) {
  opacity: 1;
  transform: translate3d(0, 0, 0) scale(1);
}
.mc-layer.is-open .mc-card:nth-child(2):not(.is-closed) { transition-delay: 0.045s; }
.mc-layer.is-open .mc-card:nth-child(3):not(.is-closed) { transition-delay: 0.09s; }
.mc-layer.is-open .mc-card:hover:not(.is-closed) {
  transition-delay: 0s;
  transform: translateY(-4px) scale(1.025);
}
.mc-spaces-bar {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 12px;
}
.mc-space-thumb {
  min-width: 84px;
  height: 46px;
  padding: 6px 10px;
  border-radius: 9px;
  display: inline-flex;
  align-items: flex-end;
  justify-content: center;
  background: linear-gradient(155deg, rgba(40, 62, 110, 0.42), rgba(14, 20, 36, 0.82));
  border: 1px solid rgba(255, 255, 255, 0.14);
  font-family: var(--font-mono);
  font-size: 10.5px;
  color: rgba(255, 255, 255, 0.72);
}
.mc-space-thumb.is-cur {
  border-color: var(--accent-bright);
  color: #ffffff;
  background: linear-gradient(155deg, rgba(47, 142, 255, 0.34), rgba(20, 32, 62, 0.88));
  box-shadow: 0 6px 20px -6px var(--accent-glow);
}

.mc-grid {
  display: flex;
  justify-content: center;
  align-items: stretch;
  max-width: 790px;
  width: 100%;
  margin: 0 auto;
}
.mc-card {
  position: relative;
  flex: 1 1 0;
  max-width: 256px;
  height: 208px;
  margin: 0 10px;
  border-radius: 14px;
  background: linear-gradient(180deg, rgba(34, 42, 62, 0.92), rgba(18, 23, 36, 0.96));
  border: 1px solid rgba(255, 255, 255, 0.15);
  padding: 14px 15px;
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
  transform: scale(0.72);
  overflow: hidden;
  pointer-events: none;
  transition-delay: 0s;
}
.mc-close-hint {
  font-family: var(--font-mono);
  font-size: 10.5px;
  color: rgba(255, 130, 124, 0.92);
  opacity: 0.85;
  transition: transform 0.2s var(--ease-swift), opacity 0.18s ease;
}
.mc-card:hover .mc-close-hint { opacity: 1; transform: translateX(2px); }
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
  transition: background-color 0.18s ease, border-color 0.18s ease, transform 0.2s var(--ease-spring);
}
.mc-reset-btn:hover { background: rgba(255, 255, 255, 0.16); border-color: rgba(255, 255, 255, 0.32); transform: translateY(-1px); }
.mc-reset-btn:active { transform: scale(0.96); }

/* Authentic Frosted Glass macOS Dock */
.mac-dock-wrap {
  display: flex;
  justify-content: center;
  padding-top: 8px;
}
.mac-dock {
  display: inline-flex;
  align-items: center;
  gap: 12px;
  padding: 8px 18px;
  border-radius: 20px;
  background: rgba(255, 255, 255, 0.10);
  backdrop-filter: blur(22px);
  border: 1px solid rgba(255, 255, 255, 0.18);
  box-shadow: 0 16px 36px rgba(0, 0, 0, 0.55), inset 0 1px 0 rgba(255, 255, 255, 0.18);
}

.dock-app {
  position: relative;
  width: 46px;
  height: 46px;
  border-radius: 12px;
  border: 1px solid rgba(255, 255, 255, 0.20);
  color: #ffffff;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  cursor: default;
  transition: transform 0.24s var(--ease-spring), box-shadow 0.22s ease;
}
.mac-dock .dock-app:hover {
  transform: translateY(-5px) scale(1.10);
}
.mac-dock .dock-app:hover + .dock-app,
.mac-dock .dock-app:has(+ .dock-app:hover) {
  transform: translateY(-2.5px) scale(1.045);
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
  transform: translateY(-6px) scale(1.11);
  box-shadow: 0 14px 34px rgba(0, 150, 255, 0.76), inset 0 1px 0 rgba(255, 255, 255, 0.75);
}
.dock-app.is-active-app:active {
  transform: translateY(-1px) scale(0.94);
}
.dock-app.is-active-app.is-bouncing {
  animation: dockBounce 0.42s var(--ease-spring);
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
  transition: transform 0.46s var(--ease-expo);
  will-change: transform;
}
.space-track.is-bump-left { animation: edgeBumpLeft 0.28s var(--ease-spring); }
.space-track.is-bump-right { animation: edgeBumpRight 0.28s var(--ease-spring); }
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
  max-width: 760px;
  height: 86%;
  border-radius: 18px;
  border: 1px solid rgba(255, 255, 255, 0.14);
  padding: 20px 24px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  gap: 16px;
  box-shadow: 0 28px 64px rgba(0, 0, 0, 0.54), inset 0 1px 0 rgba(255, 255, 255, 0.12);
  transform: scale(0.935);
  opacity: 0.62;
  transition: transform 0.46s var(--ease-expo), opacity 0.36s ease, border-color 0.3s ease;
}
.space-slide.is-current .space-desktop-card {
  transform: scale(1);
  opacity: 1;
  border-color: rgba(255, 255, 255, 0.20);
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
  display: flex;
  align-items: center;
  justify-content: center;
  background: rgba(7, 10, 18, 0.56);
  backdrop-filter: blur(8px);
  z-index: 6;
  opacity: 0;
  visibility: hidden;
  pointer-events: none;
  transition: opacity 0.26s var(--ease-expo), visibility 0.26s;
}
.cmdtab-overlay.is-open {
  opacity: 1;
  visibility: visible;
  pointer-events: auto;
}
.cmdtab-box {
  padding: 26px 34px;
  border-radius: 24px;
  background: rgba(22, 28, 44, 0.90);
  backdrop-filter: blur(28px);
  border: 1px solid rgba(255, 255, 255, 0.20);
  box-shadow: 0 28px 70px rgba(0, 0, 0, 0.72);
  text-align: center;
  transform: scale(0.93) translateY(8px);
  transition: transform 0.34s var(--ease-spring);
}
.cmdtab-overlay.is-open .cmdtab-box {
  transform: scale(1) translateY(0);
}
.cmdtab-row {
  display: flex;
  gap: 16px;
  margin-top: 16px;
}
.cmdtab-app {
  width: 68px;
  height: 68px;
  border-radius: 16px;
  border: 1px solid rgba(255, 255, 255, 0.12);
  background: rgba(255, 255, 255, 0.06);
  color: rgba(255, 255, 255, 0.78);
  font-family: var(--font-mono);
  font-size: 13px;
  font-weight: 500;
  display: flex;
  align-items: center;
  justify-content: center;
  cursor: pointer;
  transition: transform 0.26s var(--ease-spring), background-color 0.18s ease, box-shadow 0.22s ease, border-color 0.18s ease, color 0.16s ease;
}
.cmdtab-app:hover:not(.selected) {
  background: rgba(255, 255, 255, 0.11);
  color: #ffffff;
  transform: translateY(-2px);
}
.cmdtab-app.selected {
  background: linear-gradient(180deg, #4cd7ff 0%, #2563eb 100%);
  color: #ffffff;
  border-color: rgba(255, 255, 255, 0.80);
  font-weight: 700;
  transform: scale(1.12);
  box-shadow: 0 12px 30px rgba(37, 99, 235, 0.60);
}

.guard-overlay {
  position: absolute;
  inset: 0;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 16px;
  z-index: 6;
  opacity: 0;
  visibility: hidden;
  pointer-events: none;
  transition: opacity 0.28s var(--ease-expo), visibility 0.28s;
}
.guard-overlay.is-open {
  opacity: 1;
  visibility: visible;
  pointer-events: auto;
}
.guard-win {
  width: 100%;
  max-width: 680px;
  height: 84%;
  border-radius: 16px;
  background: rgba(18, 22, 34, 0.95);
  border: 1px solid rgba(255, 255, 255, 0.16);
  box-shadow: 0 24px 60px rgba(0, 0, 0, 0.65);
  padding: 16px 20px;
  display: flex;
  flex-direction: column;
  transform: scale(0.95) translateY(10px);
  transition: transform 0.36s var(--ease-expo);
}
.guard-overlay.is-open .guard-win {
  transform: scale(1) translateY(0);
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
  transition: width 0.28s var(--ease-spring), background-color 0.22s ease;
}
.space-pip.active {
  width: 26px;
  background: #ffffff;
}

/* Stage Bottom Feedback Bar (integrated cleanly as MacBook Pro lower bezel bar) */
.stage-status-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  margin: 0 -10px;
  padding: 13px 22px;
  background: rgba(9, 12, 21, 0.96);
  border-top: 1px solid rgba(255, 255, 255, 0.08);
}
.stage-status-msg {
  display: inline-flex;
  align-items: center;
  gap: 9px;
  font-size: 13px;
  color: rgba(240, 245, 255, 0.86);
}
.stage-status-text.is-swapping {
  animation: statusSwap 0.24s var(--ease-expo);
}
.live-dot {
  width: 7px;
  height: 7px;
  border-radius: 50%;
  background: var(--accent-bright);
  box-shadow: 0 0 10px var(--accent);
  flex-shrink: 0;
}
.live-dot.is-ping {
  animation: dotPing 0.45s var(--ease-expo);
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
  transition: background-color 0.15s ease, border-color 0.15s ease, transform 0.18s var(--ease-spring);
}
.step-btn:hover {
  background: rgba(255, 255, 255, 0.14);
  border-color: rgba(255, 255, 255, 0.30);
  transform: translateY(-1px);
}
.step-btn:active { transform: scale(0.93); }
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
  font-size: var(--text-h2);
  font-weight: 700;
  line-height: 1.08;
  letter-spacing: -0.036em;
  color: #ffffff;
  text-wrap: balance;
}

:where(html[lang="zh-Hans"]) h2 {
  line-height: 1.2;
  letter-spacing: -0.022em;
}

.section-lead {
  margin: 0;
  font-size: var(--text-section-lead);
  font-weight: 400;
  line-height: 1.66;
  color: var(--fg1);
  text-wrap: pretty;
}
html[lang="zh-Hans"] .section-lead {
  line-height: 1.76;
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
  transition: border-color 0.26s ease, transform 0.34s var(--ease-expo), box-shadow 0.34s ease;
}
.bento-card::before {
  content: "";
  position: absolute;
  inset: 0;
  background: radial-gradient(520px circle at var(--mx, 50%) var(--my, 0%), rgba(126, 200, 255, 0.10), transparent 56%);
  opacity: 0;
  transition: opacity 0.32s ease;
  pointer-events: none;
  z-index: 1;
}
.bento-card::after {
  content: "";
  position: absolute;
  inset: 0;
  border-radius: inherit;
  padding: 1px;
  background: radial-gradient(320px circle at var(--mx, 50%) var(--my, 0%), rgba(160, 224, 255, 0.52), transparent 62%);
  -webkit-mask: linear-gradient(#000 0 0) content-box, linear-gradient(#000 0 0);
  -webkit-mask-composite: xor;
  mask: linear-gradient(#000 0 0) content-box, linear-gradient(#000 0 0);
  mask-composite: exclude;
  opacity: 0;
  transition: opacity 0.32s ease;
  pointer-events: none;
  z-index: 2;
}
.bento-card:hover {
  border-color: var(--border-strong);
  transform: translateY(-3px);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.13), 0 32px 76px -28px rgba(0, 0, 0, 0.92), 0 0 42px -24px var(--accent-glow);
}
.bento-card:hover::before,
.bento-card:hover::after { opacity: 1; }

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
  font-size: var(--text-h3-xl);
  font-weight: 700;
  line-height: 1.15;
  letter-spacing: -0.028em;
  color: #ffffff;
  text-wrap: balance;
}
.bento-visual .bento-copy h3 {
  font-size: var(--text-h3-lg);
  letter-spacing: -0.024em;
}
html[lang="zh-Hans"] .bento-copy h3 {
  line-height: 1.26;
  letter-spacing: -0.016em;
}
.bento-copy p {
  margin: 0;
  font-size: var(--text-body-sm);
  line-height: 1.70;
  color: var(--fg1);
}
.bento-copy p strong { color: #ffffff; font-weight: 600; }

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
  transition: background-color 0.2s ease, border-color 0.2s ease, transform 0.24s var(--ease-expo);
}
.chip-row:hover {
  background: rgba(255, 255, 255, 0.065);
  border-color: rgba(126, 200, 255, 0.24);
  transform: translateX(3px);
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
  overflow: hidden;
  padding: 20px;
  border-radius: 18px;
  background:
    radial-gradient(85% 75% at 15% 10%, rgba(47, 142, 255, 0.24), transparent 62%),
    radial-gradient(75% 75% at 90% 90%, rgba(99, 102, 241, 0.20), transparent 62%),
    linear-gradient(155deg, #0f162a 0%, #090d1a 100%);
  border: 1px solid rgba(255, 255, 255, 0.10);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.12);
  transition: border-color 0.3s ease;
}
.wallpaper-stage img {
  width: 100%;
  border-radius: 12px;
  box-shadow: 0 24px 56px -14px rgba(0, 0, 0, 0.85), 0 0 0 1px rgba(255, 255, 255, 0.10);
  transition: transform 0.56s var(--ease-expo), box-shadow 0.45s ease;
  will-change: transform;
}
.bento-card:hover .wallpaper-stage {
  border-color: rgba(126, 200, 255, 0.22);
}
.bento-card:hover .wallpaper-stage img {
  transform: translateY(-2px) scale(1.018);
  box-shadow: 0 30px 66px -14px rgba(0, 0, 0, 0.92), 0 0 0 1px rgba(255, 255, 255, 0.16);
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
  font-size: var(--text-stat);
  font-weight: 800;
  line-height: 1.04;
  letter-spacing: -0.04em;
  font-variant-numeric: tabular-nums;
  background: var(--accent-grad-flow);
  background-size: 220% 100%;
  -webkit-background-clip: text;
  background-clip: text;
  -webkit-text-fill-color: transparent;
  animation: accentFlow 10s linear infinite;
  filter: drop-shadow(0 6px 22px var(--accent-soft));
}
html[lang="zh-Hans"] .bento-stat {
  font-weight: 700;
  letter-spacing: -0.025em;
}
.bento-stat.is-kinetic-in {
  animation: typeRise 0.65s var(--ease-expo) both, accentFlow 10s linear infinite;
}
.bento-tile h3 {
  margin: 0 0 7px;
  font-family: var(--font-display);
  font-size: var(--text-h3-md);
  font-weight: 600;
  line-height: 1.3;
  color: #ffffff;
  letter-spacing: -0.02em;
}
.bento-tile p {
  margin: 0;
  font-size: 14px;
  line-height: 1.66;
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
  transition: transform 0.34s var(--ease-spring), box-shadow 0.28s ease, background-color 0.24s ease;
}
.bento-tile:hover .bento-icon-pill {
  transform: scale(1.09) rotate(-4deg);
  box-shadow: 0 0 24px var(--accent-glow);
  background: rgba(56, 189, 248, 0.22);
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
  font-weight: 500;
  letter-spacing: 0.20em;
  text-transform: uppercase;
  color: var(--fg3);
  margin: 0 0 8px;
}
.secondary-h2 {
  margin: 0 0 24px;
  font-family: var(--font-display);
  font-size: var(--text-h2-quiet);
  font-weight: 600;
  line-height: 1.24;
  letter-spacing: -0.024em;
  color: rgba(246, 249, 255, 0.92);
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
  position: relative;
  background: rgba(10, 14, 24, 0.90);
  padding: 20px 22px;
  transition: background-color 0.22s ease;
}
.trust-cell::after {
  content: "";
  position: absolute;
  left: 22px;
  right: 22px;
  top: 0;
  height: 1px;
  background: linear-gradient(90deg, transparent, var(--accent-bright), transparent);
  opacity: 0;
  transform: scaleX(0.4);
  transition: opacity 0.28s ease, transform 0.34s var(--ease-expo);
}
.trust-cell:hover {
  background: rgba(15, 21, 36, 0.94);
}
.trust-cell:hover::after {
  opacity: 0.72;
  transform: scaleX(1);
}
.trust-title {
  font-family: var(--font-display);
  font-size: 15px;
  font-weight: 600;
  letter-spacing: -0.015em;
  color: #ffffff;
  margin: 0 0 5px;
}
.trust-desc {
  margin: 0;
  font-size: var(--text-caption);
  color: var(--fg2);
  line-height: 1.55;
}

.faq-accordion {
  border-top: 1px solid rgba(255, 255, 255, 0.08);
}
.faq-acc-item {
  border-bottom: 1px solid rgba(255, 255, 255, 0.075);
  overflow: hidden;
}
.faq-acc-item summary {
  list-style: none;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 18px;
  padding: 18px 2px;
  cursor: pointer;
  font-family: var(--font-display);
  font-size: 16px;
  font-weight: 600;
  letter-spacing: -0.012em;
  color: rgba(244, 248, 255, 0.90);
  transition: color 0.18s ease, transform 0.22s var(--ease-expo);
}
.faq-acc-item summary::-webkit-details-marker { display: none; }
.faq-acc-item summary:hover { color: #ffffff; transform: translateX(3px); }
.faq-acc-item summary::after {
  content: "+";
  flex-shrink: 0;
  font-family: var(--font-mono);
  font-size: 17px;
  font-weight: 400;
  color: var(--fg2);
  transition: transform 0.28s var(--ease-spring), color 0.18s ease;
}
.faq-acc-item[open] summary { color: #ffffff; }
.faq-acc-item[open] summary::after {
  transform: rotate(45deg);
  color: var(--accent-bright);
}
.faq-acc-body {
  padding: 0 2px 20px;
  font-size: var(--text-body-sm);
  font-weight: 400;
  line-height: 1.74;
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
  position: relative;
  overflow: hidden;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  gap: 10px;
  padding: 18px;
  border-radius: 16px;
  background: rgba(11, 15, 25, 0.72);
  border: 1px solid rgba(255, 255, 255, 0.075);
  transition: border-color 0.22s ease, background-color 0.22s ease, transform 0.28s var(--ease-expo), box-shadow 0.28s ease;
}
.explore-tile::before {
  content: "";
  position: absolute;
  inset: 0;
  background: radial-gradient(280px circle at var(--mx, 50%) var(--my, 0%), rgba(126, 200, 255, 0.10), transparent 62%);
  opacity: 0;
  transition: opacity 0.28s ease;
  pointer-events: none;
}
.explore-tile:hover {
  border-color: rgba(126, 200, 255, 0.30);
  background: rgba(16, 22, 36, 0.90);
  transform: translateY(-3px);
  box-shadow: 0 20px 44px -22px rgba(0, 0, 0, 0.85), 0 0 26px -18px var(--accent-glow);
}
.explore-tile:hover::before { opacity: 1; }
.explore-tile:active { transform: translateY(-1px) scale(0.99); }
.explore-tag {
  font-family: var(--font-mono);
  font-size: 10.5px;
  font-weight: 500;
  letter-spacing: 0.15em;
  text-transform: uppercase;
  color: var(--fg3);
}
.explore-tile h3 {
  margin: 7px 0 5px;
  font-family: var(--font-display);
  font-size: 15.5px;
  font-weight: 600;
  line-height: 1.36;
  letter-spacing: -0.014em;
  color: #ffffff;
  text-wrap: balance;
}
.explore-tile p {
  margin: 0;
  font-size: var(--text-caption);
  line-height: 1.58;
  color: var(--fg2);
}
.explore-arrow {
  font-family: var(--font-mono);
  font-size: var(--text-micro);
  font-weight: 500;
  color: var(--fg2);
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
  transition: border-color 0.24s ease, background-color 0.24s ease, transform 0.28s var(--ease-expo);
}
.companion-strip:hover {
  border-color: rgba(126, 200, 255, 0.26);
  background: rgba(15, 21, 35, 0.86);
  transform: translateY(-2px);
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
  transition: border-color 0.24s ease, box-shadow 0.28s ease;
}
.companion-badge-art span {
  display: block;
  height: 4px;
  border-radius: 99px;
  transition: transform 0.32s var(--ease-spring), background-color 0.24s ease, box-shadow 0.24s ease;
}
.companion-badge-art span:first-child { background: var(--accent-bright); width: 100%; }
.companion-badge-art span:last-child { background: rgba(255, 255, 255, 0.50); width: 72%; margin: 0 auto; }
.companion-strip:hover .companion-badge-art {
  border-color: rgba(142, 238, 255, 0.52);
  box-shadow: 0 0 22px -4px var(--accent-glow);
}
.companion-strip:hover .companion-badge-art span:first-child {
  transform: translateY(-1px);
  box-shadow: 0 0 8px var(--accent-bright);
}
.companion-strip:hover .companion-badge-art span:last-child {
  transform: translateY(1px) scaleX(1.12);
  background: #ffffff;
}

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
  transition: background-color 0.18s ease, border-color 0.18s ease, color 0.18s ease, transform 0.2s var(--ease-spring);
}
.companion-pill:hover {
  background: rgba(255, 255, 255, 0.12);
  border-color: rgba(255, 255, 255, 0.26);
  color: #ffffff;
  transform: translateY(-1px);
}
.companion-pill:active { transform: scale(0.97); }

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
  transition: border-color 0.28s ease, box-shadow 0.34s ease;
}
.closing-monolith::before {
  content: "";
  position: absolute;
  inset: 0;
  background: radial-gradient(520px circle at var(--mx, 50%) var(--my, 15%), rgba(126, 200, 255, 0.10), transparent 58%);
  opacity: 0;
  transition: opacity 0.34s ease;
  pointer-events: none;
}
.closing-monolith:hover {
  border-color: rgba(126, 200, 255, 0.26);
  box-shadow:
    0 1px 0 rgba(255, 255, 255, 0.18) inset,
    0 40px 100px -24px rgba(0, 0, 0, 0.94),
    0 0 60px -26px var(--accent-glow);
}
.closing-monolith:hover::before { opacity: 1; }
.closing-monolith .closing-icon {
  position: relative;
  width: 64px;
  height: 64px;
  border-radius: 16px;
  margin: 0 auto 22px;
  box-shadow: 0 16px 40px -8px rgba(0, 110, 255, 0.55), 0 0 0 1px rgba(255, 255, 255, 0.20);
  transition: transform 0.36s var(--ease-spring), box-shadow 0.32s ease;
}
.closing-monolith:hover .closing-icon {
  transform: translateY(-4px) scale(1.06);
  box-shadow: 0 22px 48px -8px rgba(47, 142, 255, 0.70), 0 0 0 1px rgba(255, 255, 255, 0.30);
}
.closing-monolith h2 {
  margin: 0 auto;
  font-size: clamp(1.95rem, 3.8vw, 44px);
  font-weight: 700;
  max-width: 620px;
}
.closing-monolith p {
  margin: 14px auto 0;
  max-width: 500px;
  font-size: 16px;
  line-height: 1.66;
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
  font-weight: 600;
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
  font-weight: 500;
  letter-spacing: 0.22em;
  text-transform: uppercase;
  color: var(--fg2);
}

.split-h2 {
  font-size: var(--text-h2-sub);
  font-weight: 700;
  letter-spacing: -0.028em;
}
html[lang="zh-Hans"] .split-h2 {
  letter-spacing: -0.018em;
}

h3 {
  margin: 0 0 10px;
  font-family: var(--font-display);
  font-size: var(--text-h3-md);
  font-weight: 600;
  line-height: 1.32;
  letter-spacing: -0.018em;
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
  position: relative;
  padding: 24px;
  border-radius: 18px;
  background: var(--card-bg);
  border: 1px solid var(--border);
  transition: border-color 0.24s ease, transform 0.28s var(--ease-expo), box-shadow 0.28s ease;
}
.obs-card:hover {
  border-color: rgba(126, 200, 255, 0.24);
  transform: translateY(-2px);
  box-shadow: 0 20px 48px -26px rgba(0, 0, 0, 0.85);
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
.faq-item { padding: 24px 0; border-bottom: 1px solid rgba(255, 255, 255, 0.08); }
.faq-item h3, .faq-item h2 {
  font-family: var(--font-display);
  font-size: var(--text-h3-md);
  font-weight: 600;
  line-height: 1.4;
  letter-spacing: -0.018em;
  margin: 0 0 10px;
  color: #ffffff;
}
.faq-item p { margin: 0; font-size: var(--text-body-sm); line-height: 1.76; color: var(--fg1); max-width: 74ch; }
.faq-item p + p { margin-top: 9px; }
.faq-item strong { color: #ffffff; font-weight: 600; }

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
  transition: background-color 0.18s ease, border-color 0.18s ease, color 0.18s ease, transform 0.22s var(--ease-spring), box-shadow 0.22s ease;
}
.copy-btn:hover { background: rgba(255, 255, 255, 0.16); border-color: rgba(255, 255, 255, 0.30); }
.copy-btn:active { transform: scale(0.94); }
.copy-btn.is-copied {
  border-color: rgba(52, 211, 153, 0.56);
  background: rgba(52, 211, 153, 0.16);
  color: #86efac;
  transform: scale(1.04);
  box-shadow: 0 0 18px -4px rgba(52, 211, 153, 0.45);
}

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
  transition: border-color 0.24s ease, transform 0.28s var(--ease-expo), box-shadow 0.28s ease;
}
.release-item:hover {
  border-color: rgba(126, 200, 255, 0.24);
  transform: translateY(-2px);
  box-shadow: 0 20px 48px -26px rgba(0, 0, 0, 0.85);
}
.release-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 10px;
  margin-bottom: 10px;
}
.release-head h2 { margin: 0; font-size: 22px; font-weight: 700; line-height: 1.24; letter-spacing: -0.02em; font-variant-numeric: tabular-nums; }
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

/* Frosted Homebrew & Checksum Modal (cohesive Screen-Edge Glass macOS sheet) */
.modal-backdrop {
  position: fixed;
  inset: 0;
  z-index: 120;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 20px;
  background: rgba(4, 6, 12, 0.76);
  backdrop-filter: blur(20px);
  -webkit-backdrop-filter: blur(20px);
  opacity: 0;
  visibility: hidden;
  pointer-events: none;
  transition: opacity 0.26s var(--ease-expo), visibility 0.26s;
}
.modal-backdrop.is-open {
  opacity: 1;
  visibility: visible;
  pointer-events: auto;
}
.modal-card {
  position: relative;
  width: 100%;
  max-width: 580px;
  max-height: min(86vh, 720px);
  overflow-y: auto;
  border-radius: 24px;
  padding: 26px 26px 22px;
  background:
    radial-gradient(82% 55% at 50% 0%, var(--accent-soft), transparent 72%),
    linear-gradient(180deg, rgba(16, 22, 36, 0.95) 0%, rgba(10, 14, 24, 0.98) 100%);
  border: 1px solid rgba(255, 255, 255, 0.14);
  box-shadow:
    inset 0 1px 0 rgba(255, 255, 255, 0.16),
    0 44px 120px -20px rgba(0, 0, 0, 0.95),
    0 0 64px -28px var(--accent-glow);
  transform: translate3d(0, 14px, 0) scale(0.95);
  transition: transform 0.36s var(--ease-spring);
}
.modal-backdrop.is-open .modal-card {
  transform: translate3d(0, 0, 0) scale(1);
}
.modal-head {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 16px;
  margin-bottom: 18px;
}
.modal-kicker {
  display: inline-block;
  margin: 0 0 6px;
  font-family: var(--font-mono);
  font-size: 11px;
  font-weight: 500;
  letter-spacing: 0.14em;
  text-transform: uppercase;
  color: var(--accent-bright);
}
.modal-title {
  margin: 0;
  font-family: var(--font-display);
  font-size: 23px;
  font-weight: 700;
  line-height: 1.2;
  letter-spacing: -0.026em;
  color: #ffffff;
}
html[lang="zh-Hans"] .modal-title {
  font-size: 21px;
  letter-spacing: -0.018em;
}
.modal-lead {
  margin: 6px 0 0;
  font-size: 14px;
  line-height: 1.6;
  color: var(--fg1);
}
.modal-close {
  flex-shrink: 0;
  width: 32px;
  height: 32px;
  border-radius: 999px;
  border: 1px solid rgba(255, 255, 255, 0.12);
  background: rgba(255, 255, 255, 0.06);
  color: rgba(255, 255, 255, 0.84);
  font-size: 17px;
  line-height: 1;
  cursor: pointer;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  transition: background-color 0.18s ease, color 0.18s ease, transform 0.22s var(--ease-spring);
}
.modal-close:hover { background: rgba(255, 255, 255, 0.16); color: #ffffff; transform: rotate(90deg); }
.modal-close:active { transform: rotate(90deg) scale(0.92); }

/* Mini macOS Terminal command card inside Brew Sheet */
.modal-terminal {
  border-radius: 15px;
  overflow: hidden;
  background: rgba(6, 9, 17, 0.94);
  border: 1px solid rgba(255, 255, 255, 0.11);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.06), 0 16px 36px -18px rgba(0, 0, 0, 0.85);
}
.modal-term-bar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  padding: 9px 12px 9px 14px;
  background: rgba(255, 255, 255, 0.035);
  border-bottom: 1px solid rgba(255, 255, 255, 0.07);
}
.modal-term-left {
  display: inline-flex;
  align-items: center;
  gap: 10px;
}
.modal-term-label {
  font-family: var(--font-mono);
  font-size: 11px;
  color: var(--fg2);
}
.modal-term-bar .copy-btn {
  position: static;
  padding: 4px 12px;
  font-size: 11.5px;
}
.modal-term-code {
  margin: 0;
  padding: 14px 16px;
  overflow-x: auto;
  font-family: var(--font-mono);
  font-size: 12px;
  line-height: 1.75;
  color: rgba(244, 248, 255, 0.94);
}
.modal-term-code code {
  background: none;
  border: 0;
  padding: 0;
  margin: 0;
  white-space: pre;
  color: inherit;
  font-size: inherit;
}

/* Progressive-disclosure collapsible details inside Brew Sheet */
.modal-acc {
  margin-top: 16px;
  border-top: 1px solid rgba(255, 255, 255, 0.08);
}
.modal-acc-item {
  border-bottom: 1px solid rgba(255, 255, 255, 0.075);
  overflow: hidden;
}
.modal-acc-item summary {
  list-style: none;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 14px;
  padding: 13px 2px;
  cursor: pointer;
  font-family: var(--font-body);
  font-size: 13.5px;
  font-weight: 500;
  color: rgba(235, 242, 255, 0.84);
  transition: color 0.18s ease, transform 0.22s var(--ease-expo);
}
.modal-acc-item summary::-webkit-details-marker { display: none; }
.modal-acc-item summary:hover { color: #ffffff; transform: translateX(2px); }
.modal-acc-item summary::after {
  content: "+";
  flex-shrink: 0;
  font-family: var(--font-mono);
  font-size: 15px;
  font-weight: 400;
  color: var(--fg2);
  transition: transform 0.28s var(--ease-spring), color 0.18s ease;
}
.modal-acc-item[open] summary { color: #ffffff; }
.modal-acc-item[open] summary::after {
  transform: rotate(45deg);
  color: var(--accent-bright);
}
.modal-acc-body {
  padding: 0 2px 15px;
  font-size: 13px;
  line-height: 1.66;
  color: var(--fg1);
}
.modal-acc-body p { margin: 0; }
.modal-acc-body p + p { margin-top: 8px; }

.modal-cmd-rows {
  display: grid;
  gap: 8px;
  margin-bottom: 10px;
}
.modal-cmd-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 6px 12px;
  padding: 7px 10px;
  border-radius: 10px;
  background: rgba(255, 255, 255, 0.03);
  border: 1px solid rgba(255, 255, 255, 0.065);
}
.modal-cmd-row span {
  font-size: 12.5px;
  color: var(--fg2);
}

.modal-steps {
  list-style: none;
  margin: 0;
  padding: 0;
  display: grid;
  gap: 10px;
}
.modal-steps li {
  display: grid;
  grid-template-columns: 22px 1fr;
  gap: 10px;
  align-items: start;
}
.modal-step-num {
  width: 22px;
  height: 22px;
  margin-top: 1px;
  border-radius: 999px;
  background: var(--accent-soft);
  border: 1px solid rgba(126, 200, 255, 0.26);
  color: var(--accent-bright);
  font-family: var(--font-mono);
  font-size: 11px;
  font-weight: 600;
  display: inline-flex;
  align-items: center;
  justify-content: center;
}
.modal-step-title {
  display: block;
  font-size: 13.5px;
  font-weight: 600;
  color: #ffffff;
  margin-bottom: 2px;
}
.modal-step-desc {
  display: block;
  font-size: 12.5px;
  line-height: 1.62;
  color: var(--fg1);
}

.modal-sha-box {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  padding: 9px 11px;
  border-radius: 10px;
  background: rgba(6, 9, 17, 0.85);
  border: 1px solid rgba(255, 255, 255, 0.08);
}
.modal-sha-box code {
  margin: 0;
  padding: 0;
  border: 0;
  background: none;
  white-space: normal;
  word-break: break-all;
  font-size: 11.5px;
  line-height: 1.5;
  color: rgba(235, 243, 255, 0.84);
}
.modal-sha-box .copy-btn {
  position: static;
  flex-shrink: 0;
  padding: 4px 10px;
  font-size: 11px;
}

.modal-foot {
  margin-top: 16px;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px 16px;
  font-family: var(--font-mono);
  font-size: 11.5px;
  color: var(--fg2);
}
.modal-dmg-link {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  color: var(--accent-bright);
  font-weight: 500;
}
.modal-dmg-link:hover { color: #ffffff; }
.modal-dmg-link:hover .arrow-glyph { transform: translateX(4px); }

@media (max-width: 960px) {
  .bento-wide { grid-template-columns: 1fr; padding: 26px; }
  .bento-visual, .bento-stack { grid-column: span 12; }
  .trust-strip, .explore-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
  .card-grid-2 { grid-template-columns: 1fr; }
}

@media (max-width: 940px) {
  .mac-notch { display: none; }
}

@media (max-width: 640px) {
  .container, .nav-bar { padding: 0 16px; }
  .nav-link:not(.nav-lang):not(.nav-icon-btn), .nav-sep { display: none; }
  .hero { padding: 44px 0 64px; }
  .mac-display { padding: 6px 6px 0; border-radius: 18px; }
  .mac-viewport { aspect-ratio: 4 / 3; min-height: 360px; border-radius: 12px 12px 3px 3px; }
  .stage-status-bar { margin: 0 -6px; padding: 12px 14px; }
  .mac-screen { padding: 14px; }
  .mac-win.w-back, .mac-win.w-front { width: 80%; }
  .win-body-split { grid-template-columns: 1fr; }
  .win-sidebar { display: none; }
  .mc-spaces-bar { gap: 8px; }
  .mc-space-thumb { min-width: 66px; height: 34px; font-size: 10px; }
  .mc-grid { flex-wrap: wrap; gap: 10px; }
  .mc-card { flex: 1 1 100%; max-width: 100%; height: 88px; margin: 0; }
  .dock-app { width: 40px; height: 40px; }
  .cmdtab-app { width: 54px; height: 54px; font-size: 11.5px; }
  .trust-strip, .explore-grid { grid-template-columns: 1fr; }
  .closing-monolith { padding: 40px 22px; }
}

@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after {
    animation-duration: 0.01ms !important;
    animation-iteration-count: 1 !important;
    transition-duration: 0.01ms !important;
  }
  .dock-app.is-active-app.is-pulsing::before,
  .scroll-progress { animation: none; display: none; }
  .js-reveal [data-reveal]:not(.is-visible),
  .js-reveal [data-reveal]:not(.is-visible) .section-intro .topic-badge,
  .js-reveal [data-reveal]:not(.is-visible) .eyebrow,
  .js-reveal [data-reveal]:not(.is-visible) .secondary-eyebrow,
  .js-reveal [data-reveal]:not(.is-visible) .section-intro h2,
  .js-reveal [data-reveal]:not(.is-visible) .split-h2,
  .js-reveal [data-reveal]:not(.is-visible) .secondary-h2,
  .js-reveal [data-reveal]:not(.is-visible) .section-intro .section-lead,
  .js-reveal [data-reveal]:not(.is-visible) > .container > .section-lead,
  .js-reveal [data-reveal]:not(.is-visible) [data-stagger] > * {
    opacity: 1;
    transform: none;
    filter: none;
    transition: none;
  }
  .js-reveal [data-reveal]:not(.is-visible) .eyebrow-rule { transform: scaleX(1); }
}
"""

INTERACTIVE_JS = """\
<script>
(function () {
  var reduceMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  /* 1. Sticky menu-bar scroll state & ambient top reading progress beam */
  var headerEl = document.getElementById('site-header');
  var progressEl = document.getElementById('scroll-progress');
  if (headerEl) {
    var scrollTicking = false;
    function syncScrollChrome() {
      scrollTicking = false;
      var y = window.scrollY || window.pageYOffset || 0;
      headerEl.classList.toggle('is-scrolled', y > 12);
      if (progressEl && !reduceMotion) {
        var docH = document.documentElement.scrollHeight - window.innerHeight;
        var ratio = docH > 0 ? Math.max(0, Math.min(1, y / docH)) : 0;
        progressEl.style.transform = 'scaleX(' + ratio.toFixed(4) + ')';
      }
    }
    window.addEventListener('scroll', function () {
      if (!scrollTicking) {
        scrollTicking = true;
        window.requestAnimationFrame(syncScrollChrome);
      }
    }, { passive: true });
    syncScrollChrome();
  }

  /* 2. Pointer-tracking specular sheen & glass rim on Bento, Explore & Closing cards */
  if (!reduceMotion) {
    document.querySelectorAll('.bento-card, .explore-tile, .closing-monolith').forEach(function (card) {
      card.addEventListener('pointermove', function (e) {
        if (e.pointerType === 'touch') return;
        var r = card.getBoundingClientRect();
        card.style.setProperty('--mx', (e.clientX - r.left) + 'px');
        card.style.setProperty('--my', (e.clientY - r.top) + 'px');
      }, { passive: true });
    });
  }

  /* 3. Progressive scroll-reveal & typographic cascade choreography */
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
      }, { rootMargin: '0px 0px -24px 0px', threshold: 0.02 });
      reveals.forEach(function (el) {
        var rect = el.getBoundingClientRect();
        if (rect.top < window.innerHeight * 0.96) {
          el.classList.add('is-visible');
        } else {
          io.observe(el);
        }
      });
    }
  }

  /* 4. Kinetic display metric count-up & typographic settle (.bento-stat) */
  if (!reduceMotion && 'IntersectionObserver' in window) {
    var stats = document.querySelectorAll('.bento-stat');
    if (stats.length) {
      var statIo = new IntersectionObserver(function (entries) {
        entries.forEach(function (entry) {
          if (!entry.isIntersecting) return;
          var el = entry.target;
          statIo.unobserve(el);
          el.classList.add('is-kinetic-in');
          var raw = (el.textContent || '').trim();
          var m = raw.match(/^([^0-9]*)(\\d+(?:\\.\\d+)?)([^0-9]*)$/);
          if (!m) return;
          var prefix = m[1];
          var targetVal = parseFloat(m[2]);
          var decimals = m[2].indexOf('.') >= 0 ? m[2].split('.')[1].length : 0;
          var suffix = m[3];
          var dur = 820;
          var startTs = null;
          function tick(ts) {
            if (!startTs) startTs = ts;
            var p = Math.min(1, (ts - startTs) / dur);
            var eased = 1 - Math.pow(1 - p, 4);
            var cur = targetVal * eased;
            el.textContent = prefix + (decimals ? cur.toFixed(decimals) : Math.round(cur)) + suffix;
            if (p < 1) {
              window.requestAnimationFrame(tick);
            } else {
              el.textContent = raw;
            }
          }
          window.requestAnimationFrame(tick);
        });
      }, { threshold: 0.35 });
      stats.forEach(function (el) { statIo.observe(el); });
    }
  }

  /* 5. Fluid macOS Segmented Control indicator pill */
  var tabContainers = [];
  function syncTabIndicator(container, instant) {
    if (!container) return;
    var ind = container._indicator;
    var active = container.querySelector('.stage-tab.is-active');
    if (!ind || !active) return;
    if (instant) ind.style.transition = 'none';
    ind.style.width = active.offsetWidth + 'px';
    ind.style.height = active.offsetHeight + 'px';
    ind.style.transform = 'translate3d(' + active.offsetLeft + 'px, ' + active.offsetTop + 'px, 0)';
    if (instant) {
      void ind.offsetWidth;
      ind.style.transition = '';
    }
    ind.classList.add('is-ready');
  }
  document.querySelectorAll('.stage-tabs').forEach(function (container) {
    var ind = document.createElement('span');
    ind.className = 'stage-tab-indicator';
    ind.setAttribute('aria-hidden', 'true');
    container.insertBefore(ind, container.firstChild);
    container._indicator = ind;
    container.classList.add('has-indicator');
    tabContainers.push(container);
    syncTabIndicator(container, true);
  });
  window.addEventListener('resize', function () {
    tabContainers.forEach(function (c) { syncTabIndicator(c, true); });
  }, { passive: true });
  if (document.fonts && document.fonts.ready) {
    document.fonts.ready.then(function () {
      tabContainers.forEach(function (c) { syncTabIndicator(c, true); });
    });
  }

  /* 6. Silky smooth Accordions (Web Animations API over native <details> in FAQ & Brew Modal) */
  if (!reduceMotion && Element.prototype.animate) {
    document.querySelectorAll('.faq-acc-item, .modal-acc-item').forEach(function (details) {
      var summary = details.querySelector('summary');
      var body = details.querySelector('.faq-acc-body, .modal-acc-body');
      if (!summary || !body) return;
      var anim = null;
      var bodyAnim = null;
      var isClosing = false;
      var isOpening = false;
      summary.addEventListener('click', function (e) {
        e.preventDefault();
        if (anim) anim.cancel();
        if (bodyAnim) bodyAnim.cancel();
        var borderY = details.offsetHeight - details.clientHeight;
        if (isClosing || !details.open) {
          var startH = details.offsetHeight + 'px';
          details.style.height = startH;
          details.open = true;
          isOpening = true;
          isClosing = false;
          window.requestAnimationFrame(function () {
            var endH = (summary.offsetHeight + body.offsetHeight + borderY) + 'px';
            anim = details.animate({ height: [startH, endH] }, { duration: 290, easing: 'cubic-bezier(0.16, 1, 0.3, 1)' });
            bodyAnim = body.animate(
              [{ opacity: 0, transform: 'translateY(-5px)' }, { opacity: 1, transform: 'translateY(0)' }],
              { duration: 260, easing: 'cubic-bezier(0.16, 1, 0.3, 1)' }
            );
            anim.onfinish = function () { details.style.height = ''; anim = null; isOpening = false; };
            anim.oncancel = function () { isOpening = false; };
          });
        } else if (isOpening || details.open) {
          isClosing = true;
          isOpening = false;
          var curH = details.offsetHeight + 'px';
          var endH = (summary.offsetHeight + borderY) + 'px';
          anim = details.animate({ height: [curH, endH] }, { duration: 220, easing: 'cubic-bezier(0.22, 1, 0.36, 1)' });
          bodyAnim = body.animate(
            [{ opacity: 1, transform: 'translateY(0)' }, { opacity: 0, transform: 'translateY(-4px)' }],
            { duration: 170, easing: 'ease-out' }
          );
          anim.onfinish = function () { details.open = false; details.style.height = ''; anim = null; isClosing = false; };
          anim.oncancel = function () { isClosing = false; };
        }
      });
    });
  }

  /* Helper: Smooth status text swap + live-dot ping */
  function swapStatusText(el, msg) {
    if (!el || !msg || el.textContent === msg) return;
    el.textContent = msg;
    if (reduceMotion) return;
    el.classList.remove('is-swapping');
    void el.offsetWidth;
    el.classList.add('is-swapping');
    var dot = el.parentElement && el.parentElement.querySelector('.live-dot');
    if (dot) {
      dot.classList.remove('is-ping');
      void dot.offsetWidth;
      dot.classList.add('is-ping');
    }
  }

  /* 7. Copy buttons & Homebrew Sheet Modal */
  document.addEventListener('click', function (e) {
    var copyBtn = e.target.closest('[data-copy]');
    if (copyBtn && navigator.clipboard) {
      navigator.clipboard.writeText(copyBtn.getAttribute('data-copy')).then(function () {
        var prev = copyBtn.getAttribute('data-orig') || copyBtn.textContent;
        copyBtn.setAttribute('data-orig', prev);
        copyBtn.textContent = '✓ ' + (copyBtn.getAttribute('data-copied') || 'Copied');
        copyBtn.classList.add('is-copied');
        clearTimeout(copyBtn._copyTimer);
        copyBtn._copyTimer = setTimeout(function () {
          copyBtn.textContent = prev;
          copyBtn.classList.remove('is-copied');
        }, 1600);
      });
      return;
    }
    var openModal = e.target.closest('[data-open-brew]');
    if (openModal) {
      var modal = document.getElementById('brew-modal');
      if (modal) {
        modal.classList.add('is-open');
        modal.setAttribute('aria-hidden', 'false');
        document.body.style.overflow = 'hidden';
      }
      return;
    }
    if (e.target.closest('[data-close-brew]') || (e.target.id === 'brew-modal')) {
      var m = document.getElementById('brew-modal');
      if (m) {
        m.classList.remove('is-open');
        m.setAttribute('aria-hidden', 'true');
        document.body.style.overflow = '';
      }
    }
  });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape') {
      var m = document.getElementById('brew-modal');
      if (m && m.classList.contains('is-open')) {
        m.classList.remove('is-open');
        m.setAttribute('aria-hidden', 'true');
        document.body.style.overflow = '';
      }
    }
  });

  /* 8. Interactive Cinema-Wide DockFlip Display Stage */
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
    var dfTabs = dockStage.querySelector('.stage-tabs');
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
      swapStatusText(statusEl, msg);
    }

    function setMode(nextMode) {
      mode = nextMode;
      dockStage.querySelectorAll('[data-df-tab]').forEach(function (btn) {
        btn.classList.toggle('is-active', btn.getAttribute('data-df-tab') === mode);
      });
      syncTabIndicator(dfTabs, false);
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
        if (!reduceMotion) {
          dockBtn.classList.remove('is-bouncing');
          void dockBtn.offsetWidth;
          dockBtn.classList.add('is-bouncing');
        }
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
      card.addEventListener('click', function () { closeMcCard(card); });
      card.addEventListener('keydown', function (e) {
        if (e.key === 'Enter' || e.key === ' ') {
          e.preventDefault();
          closeMcCard(card);
        }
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
    syncTabIndicator(dfTabs, true);
  }

  /* 9. Interactive Cinema-Wide TopSwitch Display Stage */
  var barStage = document.getElementById('stage-menubar');
  if (barStage) {
    var tsMode = 'spaces';
    var spaceIdx = 1;
    var appIdx = 0;
    var lastWheel = 0;
    var track = document.getElementById('ts-space-track');
    var slides = barStage.querySelectorAll('.space-slide');
    var hud = document.getElementById('ts-cmdtab-overlay');
    var guard = document.getElementById('ts-guard-overlay');
    var barZone = document.getElementById('ts-menubar-zone');
    var tsTabs = barStage.querySelector('.stage-tabs');
    var pips = barStage.querySelectorAll('.space-pip');
    var apps = barStage.querySelectorAll('.cmdtab-app');
    var statusEl = document.getElementById('ts-stage-status');

    function sweepBar(dir) {
      if (!barZone || reduceMotion) return;
      barZone.classList.remove('is-sweep-right', 'is-sweep-left');
      void barZone.offsetWidth;
      barZone.classList.add(dir >= 0 ? 'is-sweep-right' : 'is-sweep-left');
    }

    function bumpEdge(dir) {
      if (!track || reduceMotion) return;
      track.classList.remove('is-bump-left', 'is-bump-right');
      void track.offsetWidth;
      track.classList.add(dir < 0 ? 'is-bump-left' : 'is-bump-right');
    }

    function renderTs() {
      if (track) track.style.transform = 'translateX(-' + (spaceIdx * 33.3333) + '%)';
      slides.forEach(function (s, i) { s.classList.toggle('is-current', i === spaceIdx); });
      pips.forEach(function (p, i) { p.classList.toggle('active', i === spaceIdx); });
      if (hud) hud.classList.toggle('is-open', tsMode === 'apps');
      if (guard) guard.classList.toggle('is-open', tsMode === 'guard');
      apps.forEach(function (a, i) { a.classList.toggle('selected', i === appIdx); });
      if (statusEl) {
        var nextMsg = '';
        if (tsMode === 'guard') {
          nextMsg = statusEl.getAttribute('data-guard-msg');
        } else if (tsMode === 'apps') {
          nextMsg = statusEl.getAttribute('data-app-prefix') + ' · ' + apps[appIdx].textContent;
        } else {
          nextMsg = statusEl.getAttribute('data-space-prefix') + ' ' + (spaceIdx + 1) + ' / 3';
        }
        swapStatusText(statusEl, nextMsg);
      }
    }
    function step(dir) {
      if (tsMode === 'guard') return;
      sweepBar(dir);
      if (tsMode === 'apps') {
        appIdx = (appIdx + dir + apps.length) % apps.length;
      } else {
        var next = Math.max(0, Math.min(2, spaceIdx + dir));
        if (next === spaceIdx) {
          bumpEdge(dir);
          return;
        }
        spaceIdx = next;
      }
      renderTs();
    }
    barStage.querySelectorAll('[data-ts-tab]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        tsMode = btn.getAttribute('data-ts-tab');
        barStage.querySelectorAll('[data-ts-tab]').forEach(function (b) {
          b.classList.toggle('is-active', b === btn);
        });
        syncTabIndicator(tsTabs, false);
        renderTs();
      });
    });
    apps.forEach(function (appTile, idx) {
      appTile.addEventListener('click', function () {
        if (tsMode !== 'apps') return;
        appIdx = idx;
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
    syncTabIndicator(tsTabs, true);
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


CSS_HASH = hashlib.sha256(STYLE_CSS.encode("utf-8")).hexdigest()[:10]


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
  <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=IBM+Plex+Mono:wght@400;500;600&family=Inter:wght@400;500;600&family=Plus+Jakarta+Sans:wght@500;600;700;800&display=swap">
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
  <link rel="stylesheet" href="{prefix}style.css?v={CSS_HASH}">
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


def render_header(
    cfg: dict[str, Any],
    meta: dict[str, str],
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
    switch_label = "中文" if lang == "en" else "EN"
    switch_lang = "zh-Hans" if lang == "en" else "en"
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"
    dl_href = meta["dmg_url"]

    def current(kind: str) -> str:
        return ' aria-current="page"' if page_kind == kind else ""

    return f"""\
<a class="skip-link" href="#main">{esc(nav['skip'])}</a>
<header class="site-header" id="site-header">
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
      <a class="nav-dl" href="{esc(dl_href)}" download>{esc(nav['download'])}</a>
    </nav>
  </div>
  <div class="scroll-progress" id="scroll-progress" aria-hidden="true"></div>
</header>"""


def render_brew_modal(cfg: dict[str, Any], meta: dict[str, str], lang: str) -> str:
    loc = cfg["locales"][lang]
    is_zh = lang == "zh"
    cask = cfg["cask_name"]
    brew_cmd = "\n".join(cfg["brew_commands"])
    kicker = f"Homebrew Cask · {meta['tag']}"
    title = "通过 Homebrew 安装" if is_zh else "Install with Homebrew"
    lead = (
        "一行命令直接安装并自动接入统一源，无需单独 tap 或 trust。"
        if is_zh
        else "One command to install and stay updated — no separate brew tap or trust needed."
    )
    copy_cmd_lbl = "复制命令" if is_zh else "Copy"
    acc_manage = "升级、卸载与源说明" if is_zh else "Upgrade, uninstall & tap details"
    acc_setup = "首次打开与辅助功能授权（3 步）" if is_zh else "First launch & Accessibility setup (3 steps)"
    acc_sha = f"DMG SHA-256 校验值（{meta['tag']}）" if is_zh else f"DMG SHA-256 checksum ({meta['tag']})"
    upgrade_lbl = "后续升级" if is_zh else "Upgrade"
    uninstall_lbl = "卸载（加 --zap 清除偏好）" if is_zh else "Uninstall (add --zap for prefs)"
    direct_dmg_lbl = "改用 .dmg 直接下载" if is_zh else "Direct .dmg download"
    steps_li = "\n".join(
        f'            <li><span class="modal-step-num" aria-hidden="true">{idx}</span><div><span class="modal-step-title">{esc(s["title"])}</span><span class="modal-step-desc">{render_inline(s["body"])}</span></div></li>'
        for idx, s in enumerate(loc["setup_steps"], 1)
    )
    return f"""\
<div class="modal-backdrop" id="brew-modal" role="dialog" aria-modal="true" aria-labelledby="brew-modal-title" aria-hidden="true">
  <div class="modal-card">
    <div class="modal-head">
      <div>
        <span class="modal-kicker">{esc(kicker)}</span>
        <h3 class="modal-title" id="brew-modal-title">{esc(title)}</h3>
        <p class="modal-lead">{esc(lead)}</p>
      </div>
      <button class="modal-close" type="button" data-close-brew aria-label="Close">×</button>
    </div>

    <div class="modal-terminal">
      <div class="modal-term-bar">
        <div class="modal-term-left">
          <div class="win-lights" aria-hidden="true"><span></span><span></span><span></span></div>
          <span class="modal-term-label">Terminal · zsh</span>
        </div>
        <button class="copy-btn" type="button" data-copy="{esc(brew_cmd)}" data-copied="{esc(loc['copied'])}">{esc(copy_cmd_lbl)}</button>
      </div>
      <pre class="modal-term-code"><code>{esc(brew_cmd)}</code></pre>
    </div>

    <div class="modal-acc">
      <details class="modal-acc-item">
        <summary>{esc(acc_manage)}</summary>
        <div class="modal-acc-body">
          <div class="modal-cmd-rows">
            <div class="modal-cmd-row"><span>{esc(upgrade_lbl)}</span><code>brew upgrade --cask {esc(cask)}</code></div>
            <div class="modal-cmd-row"><span>{esc(uninstall_lbl)}</span><code>brew uninstall --cask {esc(cask)}</code></div>
          </div>
          <p>{render_inline(loc['install_brew_note'])}</p>
        </div>
      </details>

      <details class="modal-acc-item">
        <summary>{esc(acc_setup)}</summary>
        <div class="modal-acc-body">
          <ol class="modal-steps">
{steps_li}
          </ol>
        </div>
      </details>

      <details class="modal-acc-item">
        <summary>{esc(acc_sha)}</summary>
        <div class="modal-acc-body">
          <div class="modal-sha-box">
            <code>{esc(meta['sha256'])}</code>
            <button class="copy-btn" type="button" data-copy="{esc(meta['sha256'])}" data-copied="{esc(loc['copied'])}">{esc(loc['copy'])}</button>
          </div>
        </div>
      </details>
    </div>

    <div class="modal-foot">
      <span>macOS 13+ · Universal · MIT</span>
      <a class="modal-dmg-link" href="{esc(meta['dmg_url'])}" download>{esc(direct_dmg_lbl)} <span class="arrow-glyph" aria-hidden="true">→</span></a>
    </div>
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
    security_path = "docs/SECURITY.md" if lang == "en" else "docs/zh-Hans/SECURITY.md"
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
      <a href="{esc(repo_url)}/blob/main/{security_path}">{esc(f_copy['privacy'])}</a>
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
          <div class="mac-viewport">
            <div class="mac-menubar">
              <div class="mac-menubar-left">
                <span> Preview</span><span>File</span><span>Edit</span><span>View</span><span>Window</span>
              </div>
              <span class="mac-notch" aria-hidden="true"></span>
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
                  <div class="win-body-split">
                    <div class="win-sidebar" aria-hidden="true">
                      <div class="win-line accent"></div>
                      <div class="win-line"></div>
                      <div class="win-line w70"></div>
                      <div class="win-line w45"></div>
                    </div>
                    <div class="win-canvas" aria-hidden="true">
                      <div class="win-line accent"></div>
                      <div class="win-line"></div>
                      <div class="win-line w85"></div>
                      <div class="win-line w70"></div>
                      <div class="win-line w45"></div>
                    </div>
                  </div>
                </div>
                <div class="mac-win w-front" id="df-w2">
                  <div class="win-head">
                    <div class="win-lights"><span></span><span></span><span></span></div>
                    <span class="win-title">Release-Notes.pdf · Active</span>
                  </div>
                  <div class="win-body-split">
                    <div class="win-sidebar" aria-hidden="true">
                      <div class="win-line accent"></div>
                      <div class="win-line w70"></div>
                      <div class="win-line"></div>
                      <div class="win-line w45"></div>
                    </div>
                    <div class="win-canvas" aria-hidden="true">
                      <div class="win-line accent"></div>
                      <div class="win-line w85"></div>
                      <div class="win-line"></div>
                      <div class="win-line w70"></div>
                      <div class="win-line w45"></div>
                    </div>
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
                    <div class="win-lines"><div class="win-line accent"></div><div class="win-line"></div><div class="win-line w70"></div></div>
                    <span class="mc-close-hint">× {esc(mc_close_lbl)}</span>
                  </div>
                  <div class="mc-card" role="button" tabindex="0">
                    <div class="win-head"><div class="win-lights"><span></span><span></span><span></span></div><span class="win-title">Preview</span></div>
                    <div class="win-lines"><div class="win-line accent"></div><div class="win-line w85"></div><div class="win-line w45"></div></div>
                    <span class="mc-close-hint">× {esc(mc_close_lbl)}</span>
                  </div>
                  <div class="mc-card" role="button" tabindex="0">
                    <div class="win-head"><div class="win-lights"><span></span><span></span><span></span></div><span class="win-title">Notes</span></div>
                    <div class="win-lines"><div class="win-line accent"></div><div class="win-line w70"></div><div class="win-line w45"></div></div>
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
          </div>

          <div class="stage-status-bar">
            <span class="stage-status-msg">
              <span class="live-dot" aria-hidden="true"></span>
              <span class="stage-status-text" id="df-stage-status"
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
          <div class="mac-viewport">
            <div class="mac-menubar mac-menubar-live" id="ts-menubar-zone">
              <div class="mac-menubar-left">
                <span> TopSwitch</span>
                <span class="menubar-cue-pill">{esc(bar_cue)}</span>
              </div>
              <span class="mac-notch" aria-hidden="true"></span>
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
                      <div class="win-body-split" aria-hidden="true">
                        <div class="win-sidebar"><div class="win-line accent"></div><div class="win-line"></div><div class="win-line w70"></div><div class="win-line w45"></div></div>
                        <div class="win-canvas"><div class="win-line accent"></div><div class="win-line"></div><div class="win-line w85"></div><div class="win-line w70"></div><div class="win-line w45"></div></div>
                      </div>
                      <span class="win-title">Mail &amp; Calendar · Inbox</span>
                    </div>
                  </div>
                  <div class="space-slide is-current">
                    <div class="space-desktop-card space-d2">
                      <div class="space-label-row"><div class="win-lights"><span></span><span></span><span></span></div><span class="space-badge">Desktop 2</span></div>
                      <div class="win-body-split" aria-hidden="true">
                        <div class="win-sidebar"><div class="win-line accent"></div><div class="win-line w70"></div><div class="win-line"></div><div class="win-line w45"></div></div>
                        <div class="win-canvas"><div class="win-line accent"></div><div class="win-line w85"></div><div class="win-line"></div><div class="win-line w70"></div><div class="win-line w45"></div></div>
                      </div>
                      <span class="win-title">Xcode &amp; Terminal · Main Workspace</span>
                    </div>
                  </div>
                  <div class="space-slide">
                    <div class="space-desktop-card space-d3">
                      <div class="space-label-row"><div class="win-lights"><span></span><span></span><span></span></div><span class="space-badge">Desktop 3</span></div>
                      <div class="win-body-split" aria-hidden="true">
                        <div class="win-sidebar"><div class="win-line accent"></div><div class="win-line"></div><div class="win-line w45"></div><div class="win-line w70"></div></div>
                        <div class="win-canvas"><div class="win-line accent"></div><div class="win-line"></div><div class="win-line w70"></div><div class="win-line w85"></div><div class="win-line w45"></div></div>
                      </div>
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
          </div>

          <div class="stage-status-bar">
            <span class="stage-status-msg">
              <span class="live-dot" aria-hidden="true"></span>
              <span class="stage-status-text" id="ts-stage-status"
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
          <span class="explore-arrow">{esc(loc['nav']['compare'])} <span class="arrow-glyph" aria-hidden="true">→</span></span>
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
          <span class="explore-arrow">{esc(loc['read_guide'])} <span class="arrow-glyph" aria-hidden="true">→</span></span>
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
          <span class="explore-arrow">{esc(meta['tag'])} <span class="arrow-glyph" aria-hidden="true">→</span></span>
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
{render_header(cfg, meta, lang, rel_path, 'home', counterpart_rel)}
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
        <span class="hero-line" style="--d:0">{esc(mos['hero_line1'])}</span>
        <span class="hero-line" style="--d:1">{esc(mos['hero_line2_pre'])}<span class="hero-accent">{esc(mos['hero_line2_accent'])}</span>{esc(mos['hero_line2_post'])}</span>
      </h1>
      <p class="hero-lead">{render_inline(mos['hero_lead'])}</p>
      <div class="cta-row" id="install">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}" download>{DOWNLOAD_SVG}<span>{esc(mos['cta_primary'])}</span></a>
        <button class="btn btn-secondary" type="button" data-open-brew>{TERMINAL_SVG}<span>{esc(loc['cta_brew'])}</span></button>
        <a class="btn-ghost-link" href="{esc(repo_url)}">{GITHUB_SVG}<span>GitHub <span class="arrow-glyph" aria-hidden="true">↗</span></span></a>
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

      <div class="bento-grid" data-stagger>
        <article class="bento-card bento-wide">
          <div class="bento-copy">
            <span class="topic-badge">{esc(mos['s02_eyebrow'])}</span>
            <h3>{esc(mos['s02_title'])}</h3>
            <p>{render_inline(mos['s02_body'])}</p>
            <div class="chip-list" data-stagger>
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

        <div class="bento-stack" data-stagger>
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
      <div class="trust-strip" data-stagger>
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
      <a class="card-link" href="{faq_href}">{esc(loc['faq_more_link'])} <span class="arrow-glyph" aria-hidden="true">→</span></a>
    </div>
  </section>

  <section class="section-secondary" aria-labelledby="explore-heading" data-reveal>
    <div class="container">
      <p class="secondary-eyebrow">{esc(mos['explore_eyebrow'])}</p>
      <h2 class="secondary-h2" id="explore-heading">{esc(mos['explore_title'])}</h2>
      <div class="explore-grid" data-stagger>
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
        <a class="companion-pill" href="{esc(comp_url)}">{esc(loc['companion_cta'])} <span class="arrow-glyph" aria-hidden="true">→</span></a>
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
          <a class="btn btn-primary" href="{esc(meta['dmg_url'])}" download>{DOWNLOAD_SVG}<span>{esc(mos['cta_primary'])}</span></a>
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
{render_header(cfg, meta, lang, rel_path, 'compare', counterpart_rel)}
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

  <section class="section" aria-labelledby="matrix-heading" data-reveal>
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

  <section class="section" aria-labelledby="choose-heading" data-reveal>
    <div class="container">
      {render_eyebrow('02', eb_verdict)}
      <h2 class="split-h2" id="choose-heading">{esc(cmp_page['choose_title'])}</h2>
      <div class="card-grid-2" data-stagger>
{scenarios_html}
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section" aria-labelledby="compare-faq-heading" data-reveal>
    <div class="container">
      {render_eyebrow('03', eb_faq)}
      <h2 class="split-h2" id="compare-faq-heading">{esc(cmp_page['faq_title'])}</h2>
      <div class="faq-list">
{faqs_html}
      </div>
      <div class="cta-row">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}" download>{DOWNLOAD_SVG}<span>{esc(loc['cta_download'])} ({esc(meta['tag'])})</span></a>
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
{render_header(cfg, meta, lang, rel_path, 'faq', counterpart_rel)}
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

  <section class="section" style="padding-top:20px;" data-reveal>
    <div class="container container-reading">
      <div class="faq-list" data-stagger>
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
  <section class="section" aria-labelledby="guide-table" data-reveal>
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
{render_header(cfg, meta, lang, rel_path, 'guide', counterpart_rel)}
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
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}" download>{DOWNLOAD_SVG}<span>{esc(loc['cta_download'])} ({esc(meta['tag'])})</span></a>
        <button class="btn btn-secondary" type="button" data-open-brew>{TERMINAL_SVG}<span>{esc(loc['cta_brew'])}</span></button>
        <a class="btn btn-secondary" href="{compare_href}">{esc(loc['nav']['compare'])}</a>
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section" id="steps" aria-labelledby="steps-heading" data-reveal>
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

  <section class="section" aria-labelledby="deep-dive" data-reveal>
    <div class="container container-guide">
      {render_eyebrow('03', eb_details)}
      <h2 class="split-h2" id="deep-dive">{esc(guide['deep_dive_title'])}</h2>
      <div class="card-grid-2" data-stagger>
{sections_html}
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section" aria-labelledby="guide-faq" data-reveal>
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
{render_header(cfg, meta, lang, rel_path, 'changelog', counterpart_rel)}
<main id="main">
  <section class="hero-subpage">
    <div class="container container-reading">
      <nav class="breadcrumb" aria-label="Breadcrumb">
        <a href="{home_href}">{esc(cfg['app_name'])}</a><span>/</span><span>{esc(loc['nav']['changelog'])}</span>
      </nav>
      <h1>{esc(ch_copy['h1'])}</h1>
      <p class="hero-lead">{render_inline(ch_copy['lead'])}</p>
      <div class="cta-row">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}" download>{DOWNLOAD_SVG}<span>{esc(loc['cta_download'])} ({esc(meta['tag'])})</span></a>
        <a class="btn btn-secondary" href="{prefix}feed.xml">{esc(ch_copy['atom_cta'])}</a>
        <a class="btn btn-secondary" href="{esc(repo_url)}/releases">{GITHUB_SVG}<span>Releases</span></a>
      </div>
    </div>
  </section>

  <section class="section" style="padding-top:20px;" data-reveal>
    <div class="container container-reading">
      <div class="release-list" data-stagger>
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
  <link rel="stylesheet" href="{esc(base_url)}/style.css?v={CSS_HASH}">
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
- [User Guide (English)]({repo_url}/blob/main/docs/GUIDE.md): Setup, settings, shortcuts, and troubleshooting
- [使用指南（简体中文）]({repo_url}/blob/main/docs/zh-Hans/GUIDE.md): 完整中文安装与设置指南
- [Security & Privacy]({repo_url}/blob/main/docs/SECURITY.md) ([简体中文]({repo_url}/blob/main/docs/zh-Hans/SECURITY.md)): Exact Accessibility event scope, local storage, and source audit map
- [Homebrew & SHA-256 Verification]({repo_url}/blob/main/docs/HOMEBREW.md) ([简体中文]({repo_url}/blob/main/docs/zh-Hans/HOMEBREW.md)): Tap, upgrade, uninstall, and checksum verification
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
