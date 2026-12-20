#!/usr/bin/env python3
"""SSOT static website, JSON-LD, sitemap.xml, Atom feed, .md mirrors, and llms.txt generator.

Flagship user-first dark obsidian visual system inspired by Mos (mos.caldis.me) and
Apple/Linear editorial hierarchy: pure #000 obsidian canvas, luminous 320-streak orbital
vortex flow-field, subtle app-signature sapphire/cyan studio lighting, Plus Jakarta Sans +
Inter + IBM Plex Mono + PingFang SC typography, strict Primary -> Secondary visual
hierarchy, interactive Apple-grade macOS simulators, machined titanium bezels, collapsible
FAQ accordion, and 100% preserved SEO/GEO technical layer.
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
  --bg0: #000000;
  --bg1: #07080b;
  --fg0: rgba(255, 255, 255, 0.96);
  --fg1: rgba(255, 255, 255, 0.68);
  --fg2: rgba(255, 255, 255, 0.48);
  --fg3: rgba(255, 255, 255, 0.36);
  --border: rgba(255, 255, 255, 0.10);
  --border-soft: rgba(255, 255, 255, 0.065);
  --surface: rgba(9, 10, 14, 0.78);
  --glass: rgba(10, 11, 16, 0.64);
  --accent: #3b9eff;
  --accent-bright: #7ec4ff;
  --accent-soft: rgba(59, 158, 255, 0.14);
  --accent-glow: rgba(30, 136, 255, 0.28);
  --teal: #2ec8b0;
  --teal-ink: #06211d;
  --amber: #f5b841;
  --font-cjk: "PingFang SC", "PingFang TC", "Hiragino Sans GB", "Microsoft YaHei", sans-serif;
  --font-display: "Plus Jakarta Sans", var(--font-cjk), -apple-system, BlinkMacSystemFont, system-ui, sans-serif;
  --font-body: "Inter", var(--font-cjk), -apple-system, BlinkMacSystemFont, system-ui, sans-serif;
  --font-mono: "IBM Plex Mono", ui-monospace, "SF Mono", SFMono-Regular, Menlo, Consolas, monospace;
}

html[data-app="top-switch"] {
  --accent: #2ad0ff;
  --accent-bright: #8ee7ff;
  --accent-soft: rgba(42, 208, 255, 0.14);
  --accent-glow: rgba(42, 208, 255, 0.25);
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
  overflow-x: hidden;
  -webkit-font-smoothing: antialiased;
  -moz-osx-font-smoothing: grayscale;
  text-rendering: optimizeLegibility;
}

::selection {
  background: rgba(59, 158, 255, 0.28);
  color: #ffffff;
}

/* Layered obsidian studio atmosphere + luminous orbital vortex canvas */
.ambient-glow {
  position: fixed;
  inset: 0;
  z-index: 0;
  pointer-events: none;
  background:
    radial-gradient(64% 48% at 56% 18%, var(--accent-soft), transparent 66%),
    radial-gradient(88% 58% at 46% -4%, rgba(135, 165, 220, 0.13), transparent 58%);
}

#flow-canvas {
  position: fixed;
  inset: 0;
  width: 100%;
  height: 100%;
  z-index: 0;
  pointer-events: none;
  opacity: 0.92;
  transition: opacity 0.45s ease;
}

body::before {
  content: "";
  position: fixed;
  inset: 0;
  z-index: 1;
  pointer-events: none;
  opacity: 0.045;
  mix-blend-mode: overlay;
  background-image:
    repeating-linear-gradient(0deg, rgba(255, 255, 255, 0.045) 0 1px, transparent 2px 4px),
    repeating-linear-gradient(90deg, rgba(255, 255, 255, 0.03) 0 1px, transparent 2px 5px);
}

.site-header, main, .site-footer, .modal-backdrop {
  position: relative;
  z-index: 2;
}

img, svg { max-width: 100%; height: auto; display: block; }
a { color: rgba(255, 255, 255, 0.88); text-decoration: none; transition: color 0.16s ease, opacity 0.16s ease; }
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
  color: #000000;
  padding: 8px 14px;
  border-radius: 10px;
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

.container-narrow {
  max-width: 820px;
}

/* Progressive scroll-reveal choreography (always visible without JS) */
.js-reveal [data-reveal] {
  opacity: 0;
  transform: translateY(20px);
  transition: opacity 0.72s cubic-bezier(0.22, 1, 0.36, 1), transform 0.72s cubic-bezier(0.22, 1, 0.36, 1);
}
.js-reveal [data-reveal].is-visible {
  opacity: 1;
  transform: translateY(0);
}

/* Floating Frosted-Glass Capsule Navbar */
.site-header {
  position: fixed;
  top: 0;
  left: 0;
  right: 0;
  z-index: 60;
  padding: 16px 20px 0;
  pointer-events: none;
}

.nav-shell {
  pointer-events: auto;
  max-width: 1160px;
  margin: 0 auto;
  min-height: 60px;
  padding: 8px 16px;
  border-radius: 16px;
  background: var(--glass);
  backdrop-filter: blur(28px) saturate(180%);
  -webkit-backdrop-filter: blur(28px) saturate(180%);
  border: 1px solid rgba(255, 255, 255, 0.08);
  box-shadow: 0 1px 0 rgba(255, 255, 255, 0.08) inset, 0 18px 48px -20px rgba(0, 0, 0, 0.88);
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 14px;
}

.brand {
  display: inline-flex;
  align-items: center;
  gap: 11px;
  color: #ffffff;
  font-family: var(--font-display);
  font-size: 18px;
  font-weight: 600;
  letter-spacing: -0.025em;
  line-height: 1;
}
.brand:hover { color: #ffffff; opacity: 0.92; }
.brand img {
  width: 30px;
  height: 30px;
  border-radius: 8px;
  box-shadow: 0 4px 16px rgba(0, 120, 255, 0.25);
}

.site-nav {
  display: flex;
  align-items: center;
  gap: 6px;
  flex-wrap: wrap;
}

.nav-pill {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 6px;
  height: 36px;
  padding: 0 13px;
  border-radius: 10px;
  background: transparent;
  border: 1px solid transparent;
  color: rgba(255, 255, 255, 0.66);
  font-family: var(--font-body);
  font-size: 13.5px;
  font-weight: 500;
  transition: background-color 0.16s ease, border-color 0.16s ease, color 0.16s ease;
}
.nav-pill:hover,
.nav-pill[aria-current="page"] {
  background: rgba(255, 255, 255, 0.07);
  border-color: rgba(255, 255, 255, 0.11);
  color: #ffffff;
}

.nav-lang {
  background: rgba(255, 255, 255, 0.04);
  border-color: rgba(255, 255, 255, 0.07);
  font-family: var(--font-mono);
  font-size: 12px;
}

.nav-icon-btn {
  width: 36px;
  padding: 0;
  background: rgba(255, 255, 255, 0.04);
  border-color: rgba(255, 255, 255, 0.07);
}

/* ==========================================================================
   PRIMARY STAGE: HERO (Full-Viewport Monumental Focal Point)
   ========================================================================== */
.hero {
  position: relative;
  min-height: 96dvh;
  display: flex;
  flex-direction: column;
  justify-content: center;
  padding: 132px 0 72px;
}

.hero-subpage {
  min-height: auto;
  padding: 136px 0 46px;
}

.hero-pill {
  display: inline-flex;
  align-items: center;
  gap: 9px;
  width: fit-content;
  margin-bottom: 28px;
  padding: 6px 14px 6px 8px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.045);
  border: 1px solid rgba(255, 255, 255, 0.10);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.08);
  backdrop-filter: blur(16px);
  font-family: var(--font-mono);
  font-size: 12px;
  color: rgba(255, 255, 255, 0.78);
  letter-spacing: 0.01em;
}
.hero-pill img {
  width: 20px;
  height: 20px;
  border-radius: 5px;
}
.hero-pill-dot {
  width: 6px;
  height: 6px;
  border-radius: 50%;
  background: var(--accent-bright);
  box-shadow: 0 0 10px var(--accent);
}

.hero-title {
  margin: 0;
  font-family: var(--font-display);
  font-size: clamp(3.3rem, 7.6vw, 94px);
  font-weight: 500;
  line-height: 1.03;
  letter-spacing: -0.04em;
  color: #ffffff;
  max-width: 920px;
  text-wrap: balance;
}

html[lang="zh-Hans"] .hero-title {
  font-size: clamp(2.8rem, 6.2vw, 84px);
  font-weight: 600;
  line-height: 1.14;
  letter-spacing: -0.025em;
}

.hero-subpage h1 {
  margin: 0 0 18px;
  font-family: var(--font-display);
  font-size: clamp(2.1rem, 4.4vw, 52px);
  font-weight: 600;
  line-height: 1.1;
  letter-spacing: -0.03em;
  color: #ffffff;
  max-width: 860px;
  text-wrap: balance;
}

.underline-wrap {
  position: relative;
  display: inline-block;
  white-space: nowrap;
  color: #ffffff;
}

.hero-brush {
  position: absolute;
  left: -2%;
  right: -2%;
  bottom: -0.10em;
  width: 104%;
  height: 0.20em;
  pointer-events: none;
  overflow: visible;
  filter: drop-shadow(0 0 12px var(--accent-glow));
}

.hero-brush path {
  fill: none;
  stroke: rgba(255, 255, 255, 0.94);
  stroke-width: 2.4;
  stroke-linecap: round;
  stroke-dasharray: 260;
  stroke-dashoffset: 260;
  animation: mosStrokeIn 0.6s cubic-bezier(0.22, 1, 0.36, 1) 0.12s forwards;
}

@keyframes mosStrokeIn {
  to { stroke-dashoffset: 0; }
}

.hero-lead {
  margin: 28px 0 0;
  max-width: 560px;
  font-size: clamp(17px, 1.65vw, 19.5px);
  font-weight: 400;
  line-height: 1.68;
  color: rgba(255, 255, 255, 0.66);
  letter-spacing: -0.01em;
}
.hero-lead strong { color: rgba(255, 255, 255, 0.94); font-weight: 500; }

.cta-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 12px;
  margin-top: 38px;
}

.btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 9px;
  height: 54px;
  padding: 0 26px;
  border-radius: 14px;
  font-family: var(--font-body);
  font-size: 15px;
  font-weight: 600;
  letter-spacing: -0.005em;
  cursor: pointer;
  border: 1px solid transparent;
  transition: transform 0.18s cubic-bezier(0.22, 1, 0.36, 1), background-color 0.18s ease, border-color 0.18s ease, box-shadow 0.22s ease, color 0.16s ease;
}
.btn:hover { transform: translateY(-1.5px); }

.btn-primary {
  background: linear-gradient(180deg, #ffffff 0%, #eaeef5 100%);
  color: #050608;
  box-shadow:
    0 1px 0 rgba(255, 255, 255, 0.95) inset,
    0 14px 40px -10px var(--accent-glow),
    0 18px 46px -14px rgba(0, 0, 0, 0.92);
}
.btn-primary:hover {
  color: #000000;
  background: linear-gradient(180deg, #ffffff 0%, #f5f7fb 100%);
  box-shadow:
    0 1px 0 rgba(255, 255, 255, 1) inset,
    0 18px 50px -8px rgba(70, 170, 255, 0.42),
    0 22px 54px -14px rgba(0, 0, 0, 0.95);
}

.btn-secondary {
  background: rgba(255, 255, 255, 0.045);
  border-color: rgba(255, 255, 255, 0.13);
  color: rgba(255, 255, 255, 0.88);
  backdrop-filter: blur(14px);
}
.btn-secondary:hover {
  background: rgba(255, 255, 255, 0.09);
  border-color: rgba(255, 255, 255, 0.25);
  color: #ffffff;
}

.btn-brew {
  border-color: rgba(245, 184, 65, 0.34);
  background: rgba(245, 184, 65, 0.045);
}
.btn-brew:hover {
  border-color: rgba(245, 184, 65, 0.62);
  background: rgba(245, 184, 65, 0.10);
  box-shadow: 0 12px 34px -14px rgba(245, 184, 65, 0.32);
}

.btn-ghost-link {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  height: 54px;
  padding: 0 14px;
  color: rgba(255, 255, 255, 0.56);
  font-size: 14.5px;
  font-weight: 500;
  border-radius: 12px;
  transition: color 0.16s ease, background-color 0.16s ease;
}
.btn-ghost-link:hover {
  color: #ffffff;
  background: rgba(255, 255, 255, 0.05);
}

.hero-meta {
  margin: 20px 0 0;
  font-family: var(--font-mono);
  font-size: 12px;
  color: var(--fg2);
  letter-spacing: 0.02em;
}

.scroll-cue {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  width: fit-content;
  margin-top: 64px;
  font-family: var(--font-mono);
  font-size: 11px;
  letter-spacing: 0.24em;
  text-transform: uppercase;
  color: var(--fg3);
  transition: color 0.2s ease, transform 0.2s ease;
}
.scroll-cue:hover { color: rgba(255, 255, 255, 0.78); transform: translateY(2px); }

/* Fading Hairline Divider */
.divider-wrap {
  position: relative;
  margin: 12px auto;
  max-width: 1120px;
  padding: 0 28px;
  display: flex;
  align-items: center;
  justify-content: center;
}

.divider-line {
  width: 100%;
  height: 1px;
  background: linear-gradient(90deg, transparent 0%, rgba(255, 255, 255, 0.20) 50%, transparent 100%);
}

.divider-pill {
  position: absolute;
  padding: 5px 15px;
  border-radius: 999px;
  background: #040507;
  border: 1px solid rgba(255, 255, 255, 0.10);
  font-family: var(--font-mono);
  font-size: 10px;
  letter-spacing: 0.26em;
  text-transform: uppercase;
  color: rgba(255, 255, 255, 0.60);
}

/* ==========================================================================
   PRIMARY CHAPTERS (Spacious Editorial Cinema)
   ========================================================================== */
.section {
  padding: 84px 0;
}

.section-primary {
  padding: 108px 0;
}

.section-secondary {
  padding: 60px 0;
}

.eyebrow {
  display: inline-flex;
  align-items: center;
  gap: 12px;
  margin-bottom: 18px;
}

.eyebrow-num {
  font-family: var(--font-mono);
  font-size: 12px;
  font-weight: 500;
  letter-spacing: 0.24em;
  color: var(--accent-bright);
  opacity: 0.85;
}

.eyebrow-rule {
  width: 34px;
  height: 1px;
  background: linear-gradient(90deg, rgba(255, 255, 255, 0.36), transparent);
}

.eyebrow-label {
  font-family: var(--font-mono);
  font-size: 10.5px;
  letter-spacing: 0.26em;
  text-transform: uppercase;
  color: rgba(255, 255, 255, 0.44);
}

h2 {
  margin: 0 0 16px;
  font-family: var(--font-display);
  font-size: clamp(2.1rem, 4.2vw, 52px);
  font-weight: 500;
  line-height: 1.06;
  letter-spacing: -0.035em;
  color: #ffffff;
  text-wrap: balance;
}

html[lang="zh-Hans"] h2 {
  font-size: clamp(1.85rem, 3.6vw, 44px);
  font-weight: 600;
  line-height: 1.20;
  letter-spacing: -0.02em;
}

.split-h2 {
  font-size: clamp(1.9rem, 3.4vw, 44px);
}

/* Secondary headings: deliberately smaller & calmer to lock in visual hierarchy */
.secondary-eyebrow {
  font-family: var(--font-mono);
  font-size: 10.5px;
  letter-spacing: 0.24em;
  text-transform: uppercase;
  color: var(--fg3);
  margin-bottom: 10px;
}

.secondary-h2 {
  margin: 0 0 22px;
  font-family: var(--font-display);
  font-size: clamp(1.35rem, 2.2vw, 24px);
  font-weight: 500;
  line-height: 1.25;
  letter-spacing: -0.02em;
  color: rgba(255, 255, 255, 0.88);
}

h3 {
  margin: 0 0 8px;
  font-family: var(--font-display);
  font-size: 1.08rem;
  font-weight: 600;
  color: #ffffff;
  letter-spacing: -0.015em;
}

.section-lead {
  margin: 0 0 34px;
  max-width: 600px;
  font-size: 16.5px;
  line-height: 1.72;
  color: var(--fg1);
  text-wrap: pretty;
}
.section-lead strong { color: #ffffff; font-weight: 500; }

/* ==========================================================================
   CHAPTER 01: APPLE-GRADE INTERACTIVE macOS SIMULATOR
   Clear Before (Recessed) vs After (Illuminated Spotlight) contrast
   ========================================================================== */
.sim-grid {
  display: grid;
  grid-template-columns: 0.92fr 1.08fr;
  gap: 20px;
  align-items: stretch;
}

.sim-card {
  position: relative;
  border-radius: 22px;
  background: rgba(10, 11, 15, 0.76);
  border: 1px solid rgba(255, 255, 255, 0.08);
  box-shadow: 0 24px 64px -28px rgba(0, 0, 0, 0.92);
  overflow: hidden;
  display: flex;
  flex-direction: column;
  transition: border-color 0.25s ease, transform 0.25s ease;
}

.sim-card-muted {
  opacity: 0.84;
}
.sim-card-muted:hover { opacity: 0.96; }

.sim-card-active {
  background: linear-gradient(180deg, rgba(16, 20, 30, 0.92) 0%, rgba(8, 9, 13, 0.95) 100%);
  border-color: rgba(96, 175, 255, 0.28);
  box-shadow:
    0 1px 0 rgba(145, 210, 255, 0.30) inset,
    0 28px 90px -24px var(--accent-glow),
    0 24px 64px -20px rgba(0, 0, 0, 0.96);
}
.sim-card-active::before {
  content: "";
  position: absolute;
  top: 0;
  left: 12%;
  right: 12%;
  height: 1px;
  background: linear-gradient(90deg, transparent, var(--accent-bright), transparent);
  opacity: 0.85;
  pointer-events: none;
}

.sim-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 15px 20px;
  border-bottom: 1px solid rgba(255, 255, 255, 0.065);
}

.sim-title {
  font-family: var(--font-display);
  font-size: 14.5px;
  font-weight: 600;
  color: rgba(255, 255, 255, 0.92);
  letter-spacing: -0.01em;
}

.sim-card-muted .sim-title {
  color: rgba(255, 255, 255, 0.66);
}

.sim-status {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  font-family: var(--font-mono);
  font-size: 11px;
  color: var(--fg2);
}

.dot {
  width: 7px;
  height: 7px;
  border-radius: 50%;
  background: rgba(255, 255, 255, 0.24);
}
.dot-live {
  background: var(--accent-bright);
  box-shadow: 0 0 12px var(--accent);
}

.sim-stage {
  position: relative;
  padding: 18px 20px;
  min-height: 296px;
  flex: 1;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  background:
    radial-gradient(90% 75% at 50% 0%, rgba(255, 255, 255, 0.035), transparent 72%),
    #06070a;
}

.sim-card-active .sim-stage {
  background:
    radial-gradient(85% 65% at 50% 10%, var(--accent-soft), transparent 72%),
    radial-gradient(70% 55% at 50% 100%, rgba(46, 200, 176, 0.06), transparent 70%),
    #06080d;
}

.sim-foot {
  padding: 14px 20px;
  border-top: 1px solid rgba(255, 255, 255, 0.065);
  background: rgba(255, 255, 255, 0.02);
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
  min-height: 58px;
}

.sim-hint {
  font-family: var(--font-mono);
  font-size: 11.5px;
  color: var(--fg1);
}
.sim-card-muted .sim-hint { color: var(--fg2); }

/* Authentic macOS Mini Menu Bar & Desktop */
.mini-bar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  height: 30px;
  padding: 0 12px;
  border-radius: 9px;
  background: rgba(255, 255, 255, 0.06);
  backdrop-filter: blur(12px);
  border: 1px solid rgba(255, 255, 255, 0.08);
  font-family: var(--font-body);
  font-size: 11.5px;
  font-weight: 500;
  color: rgba(255, 255, 255, 0.76);
  user-select: none;
  transition: background-color 0.18s ease, border-color 0.18s ease, box-shadow 0.18s ease;
}
.mini-bar-interactive {
  cursor: ns-resize;
  background: rgba(42, 208, 255, 0.10);
  border-color: rgba(42, 208, 255, 0.34);
  color: #ffffff;
  box-shadow: 0 0 22px -6px rgba(42, 208, 255, 0.35);
}
.mini-bar-interactive:hover {
  background: rgba(42, 208, 255, 0.18);
  border-color: rgba(142, 231, 255, 0.65);
  box-shadow: 0 0 28px -4px rgba(42, 208, 255, 0.55);
}

.mini-spaces-dots {
  display: inline-flex;
  align-items: center;
  gap: 5px;
}
.space-pip {
  width: 16px;
  height: 5px;
  border-radius: 99px;
  background: rgba(255, 255, 255, 0.22);
  transition: background-color 0.2s ease, width 0.2s ease;
}
.space-pip.active {
  width: 28px;
  background: #ffffff;
}

.mini-desktop {
  position: relative;
  flex: 1;
  margin: 12px 0;
  min-height: 184px;
  border-radius: 14px;
  border: 1px solid rgba(255, 255, 255, 0.075);
  background:
    radial-gradient(80% 90% at 20% 15%, rgba(35, 70, 140, 0.18), transparent 62%),
    radial-gradient(75% 85% at 85% 85%, rgba(16, 110, 125, 0.14), transparent 60%),
    #0b0c12;
  overflow: hidden;
  padding: 12px;
}

.sim-card-muted .mini-desktop {
  background:
    radial-gradient(80% 80% at 50% 20%, rgba(255, 255, 255, 0.03), transparent 65%),
    #0a0a0d;
}

.mini-win-stack {
  position: relative;
  width: 100%;
  height: 160px;
}

.mini-win {
  position: absolute;
  border-radius: 11px;
  background: linear-gradient(180deg, rgba(38, 41, 52, 0.94), rgba(22, 24, 31, 0.96));
  border: 1px solid rgba(255, 255, 255, 0.14);
  box-shadow: 0 14px 32px rgba(0, 0, 0, 0.62), inset 0 1px 0 rgba(255, 255, 255, 0.10);
  padding: 9px 11px;
  transition: transform 0.36s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.28s ease;
}
.mini-win.w1 { left: 4px; top: 4px; width: 58%; height: 88px; z-index: 2; }
.mini-win.w2 { right: 4px; top: 20px; width: 58%; height: 88px; z-index: 3; }
.mini-win.w-manual {
  left: 4px;
  right: 4px;
  bottom: 2px;
  width: auto;
  height: 32px;
  z-index: 1;
  opacity: 0.86;
  background: rgba(16, 20, 26, 0.72);
  border: 1px dashed rgba(46, 200, 176, 0.34);
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 0 11px;
  box-shadow: none;
}
.mini-win.is-hidden {
  opacity: 0;
  transform: scale(0.92);
  pointer-events: none;
}
.mini-win.is-minimized {
  opacity: 0;
  transform: translateY(78px) scale(0.26);
  pointer-events: none;
}
.mini-win.is-shaking {
  animation: microShake 0.28s ease;
}
@keyframes microShake {
  0%, 100% { transform: translateX(0); }
  25% { transform: translateX(-4px); }
  75% { transform: translateX(4px); }
}

/* Authentic macOS Traffic Lights */
.win-lights {
  display: flex;
  gap: 5px;
  margin-bottom: 9px;
}
.win-lights span {
  width: 7.5px;
  height: 7.5px;
  border-radius: 50%;
}
.win-lights span:nth-child(1) { background: #ff5f57; }
.win-lights span:nth-child(2) { background: #febc2e; }
.win-lights span:nth-child(3) { background: #28c840; }
.sim-card-muted .win-lights span { opacity: 0.45; }

.win-bar-sk {
  height: 6px;
  border-radius: 99px;
  background: rgba(255, 255, 255, 0.13);
  margin-bottom: 6px;
}
.win-bar-sk.short { width: 54%; opacity: 0.65; }
.win-tag {
  font-family: var(--font-mono);
  font-size: 10px;
  color: rgba(255, 255, 255, 0.66);
}
.manual-badge {
  font-family: var(--font-mono);
  font-size: 9.5px;
  color: var(--teal);
}

/* Authentic Frosted Glass macOS Mini Dock */
.mini-dock {
  display: inline-flex;
  align-items: center;
  gap: 10px;
  margin: 0 auto;
  padding: 7px 14px;
  border-radius: 16px;
  background: rgba(255, 255, 255, 0.08);
  backdrop-filter: blur(18px);
  border: 1px solid rgba(255, 255, 255, 0.14);
  box-shadow: 0 10px 26px rgba(0, 0, 0, 0.55), inset 0 1px 0 rgba(255, 255, 255, 0.12);
}

.dock-btn {
  position: relative;
  width: 38px;
  height: 38px;
  border-radius: 10px;
  border: 1px solid rgba(255, 255, 255, 0.16);
  background: linear-gradient(180deg, #323642, #1f222b);
  color: #ffffff;
  cursor: default;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  transition: transform 0.16s cubic-bezier(0.22, 1, 0.36, 1), box-shadow 0.18s ease;
}
.dock-ico-finder {
  background: linear-gradient(180deg, #4db4ff 0%, #1a6dff 100%);
  border-color: rgba(255, 255, 255, 0.26);
}
.dock-ico-mail {
  background: linear-gradient(180deg, #38a8ff 0%, #0d58e6 100%);
  border-color: rgba(255, 255, 255, 0.22);
}
.dock-btn.active-app {
  cursor: pointer;
  background: linear-gradient(180deg, #3cd3ff 0%, #0066ff 100%);
  border-color: rgba(255, 255, 255, 0.58);
  box-shadow: 0 6px 20px rgba(0, 128, 255, 0.45), inset 0 1px 0 rgba(255, 255, 255, 0.5);
}
.dock-btn.active-app:hover {
  transform: translateY(-4px) scale(1.06);
  box-shadow: 0 10px 28px rgba(0, 148, 255, 0.65), inset 0 1px 0 rgba(255, 255, 255, 0.65);
}
.dock-btn.active-app::after {
  content: "";
  position: absolute;
  bottom: -6px;
  width: 4px;
  height: 4px;
  border-radius: 50%;
  background: #ffffff;
}
.sim-card-active .dock-btn.active-app.is-pulsing::before {
  content: "";
  position: absolute;
  inset: -5px;
  border-radius: 13px;
  border: 1.5px solid rgba(126, 196, 255, 0.72);
  animation: dockPulse 2.1s cubic-bezier(0.22, 1, 0.36, 1) infinite;
}
@keyframes dockPulse {
  0% { opacity: 0.85; transform: scale(0.96); }
  70% { opacity: 0; transform: scale(1.22); }
  100% { opacity: 0; transform: scale(1.22); }
}

.mode-pills {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.mode-pill {
  padding: 5px 11px;
  border-radius: 999px;
  border: 1px solid rgba(255, 255, 255, 0.12);
  background: rgba(255, 255, 255, 0.04);
  color: var(--fg1);
  font-family: var(--font-mono);
  font-size: 11px;
  cursor: pointer;
  transition: all 0.16s ease;
}
.mode-pill:hover {
  border-color: rgba(255, 255, 255, 0.26);
  color: #ffffff;
}
.mode-pill.is-on {
  background: #ffffff;
  color: #050608;
  border-color: #ffffff;
  font-weight: 600;
}

/* TopSwitch Simulator Spaces & Glass HUD */
.space-track {
  display: flex;
  width: 300%;
  height: 140px;
  transition: transform 0.38s cubic-bezier(0.22, 1, 0.36, 1);
}
.space-slide {
  width: 33.3333%;
  padding: 5px;
  display: flex;
  flex-direction: column;
}
.space-card {
  height: 100%;
  border-radius: 11px;
  border: 1px solid rgba(255, 255, 255, 0.12);
  padding: 12px 14px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.09);
}
.space-card-1 {
  background: radial-gradient(90% 90% at 15% 15%, rgba(59, 158, 255, 0.24), transparent 65%), #12151f;
}
.space-card-2 {
  background: radial-gradient(90% 90% at 85% 20%, rgba(46, 200, 176, 0.22), transparent 65%), #11181c;
}
.space-card-3 {
  background: radial-gradient(90% 90% at 50% 10%, rgba(138, 118, 255, 0.22), transparent 65%), #151320;
}

.cmdtab-hud {
  position: absolute;
  inset: 14px;
  border-radius: 14px;
  background: rgba(16, 18, 26, 0.90);
  backdrop-filter: blur(22px);
  border: 1px solid rgba(255, 255, 255, 0.18);
  box-shadow: 0 20px 50px rgba(0, 0, 0, 0.72);
  display: none;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 11px;
  z-index: 6;
}
.cmdtab-hud.is-open { display: flex; }
.cmdtab-row {
  display: flex;
  gap: 10px;
}
.cmdtab-app {
  width: 44px;
  height: 44px;
  border-radius: 11px;
  border: 1px solid rgba(255, 255, 255, 0.12);
  background: rgba(255, 255, 255, 0.06);
  color: rgba(255, 255, 255, 0.78);
  font-family: var(--font-mono);
  font-size: 11px;
  font-weight: 500;
  display: flex;
  align-items: center;
  justify-content: center;
  transition: transform 0.16s ease, background-color 0.16s ease;
}
.cmdtab-app.selected {
  background: linear-gradient(180deg, #3cd3ff, #0066ff);
  color: #ffffff;
  border-color: rgba(255, 255, 255, 0.7);
  font-weight: 700;
  transform: scale(1.08);
  box-shadow: 0 6px 20px rgba(0, 140, 255, 0.48);
}

.scroll-feed {
  height: 140px;
  overflow-y: auto;
  padding-right: 4px;
  mask-image: linear-gradient(to bottom, transparent, #000 14%, #000 86%, transparent);
  -webkit-mask-image: linear-gradient(to bottom, transparent, #000 14%, #000 86%, transparent);
}
.scroll-row {
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 7px 6px;
  border-bottom: 1px solid rgba(255, 255, 255, 0.05);
  font-family: var(--font-mono);
  font-size: 11px;
  color: var(--fg2);
}
.scroll-row-bar {
  flex: 1;
  height: 6px;
  border-radius: 99px;
  background: rgba(255, 255, 255, 0.09);
}

/* Mos-style hairline range sliders */
.param-bar {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 16px;
  width: 100%;
}
.param-item label {
  display: flex;
  justify-content: space-between;
  font-family: var(--font-mono);
  font-size: 11px;
  color: var(--fg2);
  margin-bottom: 6px;
  font-variant-numeric: tabular-nums;
}
.param-item label span { color: rgba(255, 255, 255, 0.90); }
.param-item input[type="range"] {
  width: 100%;
  appearance: none;
  height: 2px;
  border-radius: 99px;
  background: rgba(255, 255, 255, 0.22);
  outline: none;
}
.param-item input[type="range"]::-webkit-slider-thumb {
  appearance: none;
  width: 13px;
  height: 13px;
  border-radius: 50%;
  background: #ffffff;
  box-shadow: 0 0 12px var(--accent-glow);
  cursor: pointer;
}

/* ==========================================================================
   CHAPTERS 02 & 03: STUDIO-LIT TITANIUM BEZEL SHOWCASES
   ========================================================================== */
.split-grid {
  display: grid;
  grid-template-columns: repeat(12, minmax(0, 1fr));
  gap: 48px;
  align-items: center;
}

.col-media { grid-column: span 7; position: relative; }
.col-copy { grid-column: span 5; }
.split-flip .col-copy { order: 1; }
.split-flip .col-media { order: 2; }

.bezel-wrap {
  position: relative;
}
.bezel-halo {
  position: absolute;
  inset: -34px;
  border-radius: 40px;
  background:
    radial-gradient(56% 52% at 50% 42%, var(--accent-soft), transparent 72%),
    radial-gradient(62% 58% at 50% 50%, rgba(160, 175, 205, 0.14), transparent 76%);
  filter: blur(46px);
  pointer-events: none;
  z-index: 0;
}
.bezel-frame {
  position: relative;
  z-index: 1;
  padding: 12px;
  border-radius: 24px;
  background: linear-gradient(180deg, #2d2f38 0%, #16171d 100%);
  border: 1px solid rgba(255, 255, 255, 0.13);
  box-shadow:
    0 1px 0 rgba(255, 255, 255, 0.18) inset,
    0 54px 120px -30px rgba(0, 0, 0, 0.96);
}
.bezel-frame img {
  width: 100%;
  border-radius: 14px;
  background: #1b1c22;
  border: 1px solid rgba(255, 255, 255, 0.07);
}

/* Precision Spec Rows */
.spec-dl {
  margin: 26px 0 0;
  border-top: 1px solid rgba(255, 255, 255, 0.09);
  border-bottom: 1px solid rgba(255, 255, 255, 0.09);
}
.spec-row {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 16px;
  padding: 12px 2px;
  border-bottom: 1px solid rgba(255, 255, 255, 0.065);
}
.spec-row:last-child { border-bottom: 0; }
.spec-row dt {
  font-family: var(--font-mono);
  font-size: 12px;
  color: var(--fg2);
}
.spec-row dd {
  margin: 0;
  font-family: var(--font-body);
  font-size: 13.5px;
  font-weight: 500;
  color: rgba(255, 255, 255, 0.92);
  text-align: right;
}

.teal-pill {
  display: inline-flex;
  align-items: center;
  gap: 10px;
  margin-top: 22px;
  padding: 6px 14px 6px 6px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.035);
  border: 1px solid rgba(255, 255, 255, 0.09);
  font-family: var(--font-mono);
  font-size: 11.5px;
  line-height: 1.4;
  color: var(--fg1);
}
.teal-chip {
  flex-shrink: 0;
  white-space: nowrap;
  padding: 3px 10px;
  border-radius: 999px;
  background: var(--teal);
  color: var(--teal-ink);
  font-weight: 700;
  font-size: 11px;
}

/* ==========================================================================
   SECONDARY ZONE: QUIET TRUST STRIP, COLLAPSIBLE FAQ, EXPLORE DOCK
   Visually subordinated so Primary Hero + Simulator + Showcases own the stage
   ========================================================================== */
.trust-strip {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 1px;
  border-radius: 18px;
  overflow: hidden;
  border: 1px solid rgba(255, 255, 255, 0.08);
  background: rgba(255, 255, 255, 0.06);
}
.trust-cell {
  background: rgba(7, 8, 12, 0.92);
  padding: 20px 22px;
}
.trust-title {
  font-family: var(--font-display);
  font-size: 14.5px;
  font-weight: 600;
  color: rgba(255, 255, 255, 0.90);
  margin: 0 0 4px;
  letter-spacing: -0.01em;
}
.trust-desc {
  margin: 0;
  font-size: 13px;
  color: var(--fg2);
  line-height: 1.5;
}

/* Collapsible Accordion FAQ (100% DOM-present for SEO/GEO, visually compact for users) */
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
  padding: 18px 2px;
  cursor: pointer;
  font-family: var(--font-body);
  font-size: 15.5px;
  font-weight: 500;
  color: rgba(255, 255, 255, 0.86);
  transition: color 0.16s ease;
}
.faq-acc-item summary::-webkit-details-marker { display: none; }
.faq-acc-item summary:hover { color: #ffffff; }
.faq-acc-item summary::after {
  content: "+";
  flex-shrink: 0;
  font-family: var(--font-mono);
  font-size: 18px;
  font-weight: 400;
  color: var(--fg2);
  transition: transform 0.2s ease, color 0.16s ease;
}
.faq-acc-item[open] summary { color: #ffffff; }
.faq-acc-item[open] summary::after {
  transform: rotate(45deg);
  color: var(--accent-bright);
}
.faq-acc-body {
  padding: 0 2px 20px;
  font-size: 14.5px;
  line-height: 1.7;
  color: var(--fg1);
  max-width: 72ch;
}
.faq-acc-body p { margin: 0; }
.faq-acc-body p + p { margin-top: 8px; }

/* Compact Secondary Exploration Dock (links to Compare, Guides, Changelog) */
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
  padding: 18px 18px 16px;
  border-radius: 16px;
  background: rgba(9, 10, 14, 0.72);
  border: 1px solid rgba(255, 255, 255, 0.075);
  transition: border-color 0.18s ease, background-color 0.18s ease, transform 0.18s ease;
}
.explore-tile:hover {
  border-color: rgba(255, 255, 255, 0.18);
  background: rgba(15, 17, 24, 0.86);
  transform: translateY(-2px);
}
.explore-tag {
  font-family: var(--font-mono);
  font-size: 10px;
  letter-spacing: 0.18em;
  text-transform: uppercase;
  color: var(--fg3);
}
.explore-tile h3 {
  margin: 6px 0 4px;
  font-size: 14.5px;
  font-weight: 600;
  line-height: 1.38;
  color: rgba(255, 255, 255, 0.90);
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
  color: rgba(255, 255, 255, 0.56);
}
.explore-tile:hover .explore-arrow { color: var(--accent-bright); }

/* Sleek Low-Profile Companion Strip */
.companion-strip {
  margin-top: 14px;
  padding: 18px 22px;
  border-radius: 16px;
  background: rgba(9, 10, 15, 0.72);
  border: 1px solid rgba(255, 255, 255, 0.075);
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
  min-width: 0;
}
.companion-badge-art {
  flex-shrink: 0;
  width: 44px;
  height: 44px;
  border-radius: 12px;
  background: linear-gradient(180deg, rgba(42, 208, 255, 0.16), rgba(0, 82, 255, 0.14));
  border: 1px solid rgba(96, 185, 255, 0.24);
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  padding: 7px 6px;
}
.companion-badge-art span {
  display: block;
  height: 4px;
  border-radius: 99px;
}
.companion-badge-art span:first-child { background: var(--accent-bright); width: 100%; }
.companion-badge-art span:last-child { background: rgba(255, 255, 255, 0.45); width: 72%; margin: 0 auto; }

.companion-copy strong {
  display: block;
  font-family: var(--font-mono);
  font-size: 10px;
  letter-spacing: 0.2em;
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
  padding: 0 15px;
  border-radius: 10px;
  background: rgba(255, 255, 255, 0.05);
  border: 1px solid rgba(255, 255, 255, 0.11);
  font-size: 13px;
  font-weight: 500;
  color: rgba(255, 255, 255, 0.88);
  white-space: nowrap;
}
.companion-pill:hover {
  background: rgba(255, 255, 255, 0.10);
  border-color: rgba(255, 255, 255, 0.24);
  color: #ffffff;
}

/* ==========================================================================
   FINALE: GRAND CLOSING CONVERSION STAGE
   ========================================================================== */
.closing-cta {
  position: relative;
  padding: 120px 0 108px;
  text-align: center;
  overflow: hidden;
}
.closing-cta::before {
  content: "";
  position: absolute;
  left: 50%;
  bottom: -110px;
  transform: translateX(-50%);
  width: min(860px, 95vw);
  height: 300px;
  background: radial-gradient(50% 60% at 50% 60%, var(--accent-soft), transparent 72%);
  filter: blur(42px);
  pointer-events: none;
}
.closing-cta h2 {
  margin: 0 auto;
  font-size: clamp(2.4rem, 5.4vw, 66px);
  font-weight: 500;
  line-height: 1.06;
  letter-spacing: -0.038em;
  max-width: 780px;
  background: linear-gradient(180deg, #ffffff 30%, rgba(255, 255, 255, 0.72) 100%);
  -webkit-background-clip: text;
  background-clip: text;
  -webkit-text-fill-color: transparent;
}
html[lang="zh-Hans"] .closing-cta h2 {
  font-size: clamp(2.1rem, 4.4vw, 56px);
  font-weight: 600;
  line-height: 1.18;
}
.closing-cta .cta-row {
  justify-content: center;
  margin-top: 34px;
}

/* ==========================================================================
   SUBPAGE COMPONENTS (Compare, Guides, FAQ, Changelog)
   ========================================================================== */
.card-grid-3 {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 16px;
}
.card-grid-2 {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 16px;
}

.obs-card {
  padding: 24px;
  border-radius: 18px;
  background: rgba(9, 10, 14, 0.80);
  border: 1px solid rgba(255, 255, 255, 0.085);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.04);
  transition: border-color 0.18s ease, background-color 0.18s ease;
}
.obs-card:hover {
  border-color: rgba(255, 255, 255, 0.17);
  background: rgba(14, 16, 22, 0.88);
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
  color: rgba(255, 255, 255, 0.72);
}
.card-link:hover { color: var(--accent-bright); }

.table-wrap {
  overflow-x: auto;
  border-radius: 18px;
  background: rgba(8, 9, 13, 0.86);
  border: 1px solid rgba(255, 255, 255, 0.09);
}
table {
  width: 100%;
  border-collapse: collapse;
  font-size: 14px;
}
th, td {
  padding: 13px 14px;
  text-align: left;
  border-bottom: 1px solid rgba(255, 255, 255, 0.07);
  vertical-align: top;
}
thead th {
  font-family: var(--font-mono);
  font-size: 10.5px;
  line-height: 1.45;
  letter-spacing: 0.08em;
  text-transform: uppercase;
  color: var(--fg2);
  background: rgba(255, 255, 255, 0.03);
  white-space: normal;
}
tbody td { color: var(--fg1); }
tbody tr:last-child td { border-bottom: 0; }
tbody tr.highlight-row { background: rgba(59, 158, 255, 0.075); }
tbody tr.highlight-row td { color: rgba(255, 255, 255, 0.95); }
tbody tr.highlight-row td:first-child { font-weight: 700; color: #ffffff; }

.faq-list {
  border-top: 1px solid rgba(255, 255, 255, 0.09);
}
.faq-item {
  padding: 22px 0;
  border-bottom: 1px solid rgba(255, 255, 255, 0.08);
}
.faq-item h3, .faq-item h2 {
  font-family: var(--font-body);
  font-size: 17px;
  font-weight: 600;
  line-height: 1.45;
  letter-spacing: -0.01em;
  margin: 0 0 8px;
  color: #ffffff;
}
.faq-item p {
  margin: 0;
  font-size: 15px;
  color: var(--fg1);
  max-width: 78ch;
}
.faq-item p + p { margin-top: 8px; }

code {
  font-family: var(--font-mono);
  font-size: 0.87em;
  padding: 2px 6px;
  border-radius: 6px;
  background: rgba(255, 255, 255, 0.08);
  color: rgba(255, 255, 255, 0.92);
}

.code-block {
  position: relative;
  border-radius: 14px;
  padding: 42px 18px 16px;
  background: #07080c;
  border: 1px solid rgba(255, 255, 255, 0.10);
  overflow-x: auto;
  font-family: var(--font-mono);
  font-size: 12.5px;
  line-height: 1.65;
  color: rgba(255, 255, 255, 0.88);
  margin: 14px 0;
}
.code-block pre { margin: 0; white-space: pre; }
.code-block code { background: none; padding: 0; }

.copy-btn {
  position: absolute;
  top: 10px;
  right: 10px;
  padding: 5px 11px;
  border-radius: 8px;
  border: 1px solid rgba(255, 255, 255, 0.16);
  background: rgba(255, 255, 255, 0.06);
  color: rgba(255, 255, 255, 0.90);
  font-family: var(--font-mono);
  font-size: 11px;
  cursor: pointer;
}
.copy-btn:hover { background: rgba(255, 255, 255, 0.14); }

.steps-list {
  margin: 16px 0 0;
  padding-left: 20px;
}
.steps-list li {
  margin-bottom: 12px;
  color: var(--fg1);
  font-size: 15px;
}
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
  background: rgba(9, 10, 14, 0.82);
  border: 1px solid rgba(255, 255, 255, 0.09);
}
.release-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 10px;
  margin-bottom: 10px;
}
.release-head h2 {
  margin: 0;
  font-size: 22px;
  line-height: 1.25;
}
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
  margin-bottom: 18px;
  font-family: var(--font-mono);
  font-size: 12px;
  color: var(--fg2);
}

.meta-row {
  display: flex;
  flex-wrap: wrap;
  gap: 8px 14px;
  margin: 0 0 22px;
  font-family: var(--font-mono);
  font-size: 12px;
  color: var(--fg2);
}

/* Minimalist Footer */
.site-footer {
  border-top: 1px solid rgba(255, 255, 255, 0.075);
  padding: 30px 0 72px;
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
.footer-links {
  display: flex;
  flex-wrap: wrap;
  gap: 10px 16px;
}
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
  background: rgba(0, 0, 0, 0.76);
  backdrop-filter: blur(18px);
}
.modal-backdrop.is-open { display: flex; }
.modal-card {
  width: 100%;
  max-width: 680px;
  border-radius: 22px;
  padding: 26px 28px;
  background: #0a0b10;
  border: 1px solid rgba(255, 255, 255, 0.14);
  box-shadow: 0 44px 130px rgba(0, 0, 0, 0.94), inset 0 1px 0 rgba(255, 255, 255, 0.09);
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
  border-radius: 9px;
  border: 1px solid rgba(255, 255, 255, 0.12);
  background: rgba(255, 255, 255, 0.05);
  color: #ffffff;
  font-size: 16px;
  cursor: pointer;
}
.modal-close:hover { background: rgba(255, 255, 255, 0.14); }

@media (max-width: 960px) {
  .sim-grid, .card-grid-3, .card-grid-2 {
    grid-template-columns: 1fr;
  }
  .trust-strip, .explore-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
  .split-grid { grid-template-columns: 1fr; gap: 28px; }
  .col-media, .col-copy { grid-column: auto; }
  .split-flip .col-copy { order: 2; }
  .split-flip .col-media { order: 1; }
}

@media (max-width: 640px) {
  .container { padding: 0 18px; }
  .site-header { padding: 10px 10px 0; }
  .nav-shell { padding: 8px 12px; }
  .brand { font-size: 16px; }
  .nav-pill { height: 34px; padding: 0 10px; font-size: 12px; }
  .hero { padding: 114px 0 54px; min-height: auto; }
  .section-primary { padding: 68px 0; }
  .btn { height: 48px; padding: 0 20px; font-size: 14px; }
  .trust-strip, .explore-grid { grid-template-columns: 1fr; }
  .closing-cta { padding: 72px 0 68px; }
}

@media (prefers-reduced-motion: reduce) {
  .hero-brush path { animation: none; stroke-dashoffset: 0; }
  .dock-btn.active-app.is-pulsing::before { animation: none; display: none; }
  #flow-canvas { display: none; }
  .js-reveal [data-reveal] { opacity: 1; transform: none; transition: none; }
}
"""

INTERACTIVE_JS = """\
<script>
(function () {
  var reduceMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  /* 1. Luminous 320-streak orbital vortex flow-field (Mos signature atmosphere + subtle mouse parallax) */
  var canvas = document.getElementById('flow-canvas');
  if (canvas && !reduceMotion) {
    var ctx = canvas.getContext('2d');
    var w = 0, h = 0, dpr = Math.min(window.devicePixelRatio || 1, 2);
    var particles = [];
    var mx = 0, my = 0, tx = 0, ty = 0;

    function spawn(randomLife) {
      var maxR = Math.hypot(w, h) * 0.64;
      var minR = Math.min(w, h) * 0.09;
      var radius = minR + Math.pow(Math.random(), 0.72) * (maxR - minR);
      var theta = Math.random() * Math.PI * 2;
      var isTinted = Math.random() < 0.24;
      return {
        r: radius,
        a: theta,
        speed: (0.0006 + Math.random() * 0.00125) * (0.45 + 240 / (radius + 140)),
        len: 28 + Math.random() * 54,
        width: 0.7 + Math.random() * 0.85,
        maxAlpha: 0.18 + Math.random() * 0.36,
        life: randomLife ? Math.random() : 0,
        lifeSpeed: 0.0020 + Math.random() * 0.0032,
        drift: (Math.random() - 0.5) * 0.08,
        rgb: isTinted ? '142,216,255' : '255,255,255'
      };
    }

    function resize() {
      w = window.innerWidth;
      h = window.innerHeight;
      canvas.width = Math.floor(w * dpr);
      canvas.height = Math.floor(h * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      var count = Math.min(440, Math.max(180, Math.floor((w * h) / 3000)));
      particles = [];
      for (var i = 0; i < count; i++) particles.push(spawn(true));
    }
    resize();
    window.addEventListener('resize', resize, { passive: true });
    window.addEventListener('mousemove', function (e) {
      tx = ((e.clientX / Math.max(w, 1)) - 0.5) * 34;
      ty = ((e.clientY / Math.max(h, 1)) - 0.5) * 24;
    }, { passive: true });

    function updateCanvasOpacity() {
      var y = window.scrollY || 0;
      var fade = Math.max(0.36, 0.92 - (y / 900) * 0.56);
      canvas.style.opacity = fade.toFixed(2);
    }
    updateCanvasOpacity();
    window.addEventListener('scroll', updateCanvasOpacity, { passive: true });

    function tick() {
      ctx.clearRect(0, 0, w, h);
      mx += (tx - mx) * 0.04;
      my += (ty - my) * 0.04;
      var cx = w * 0.44 + mx;
      var cy = h * 0.45 + my;

      for (var i = 0; i < particles.length; i++) {
        var p = particles[i];
        p.a += p.speed;
        p.r += p.drift;
        p.life += p.lifeSpeed;
        if (p.life >= 1) {
          particles[i] = spawn(false);
          continue;
        }
        var env = Math.sin(p.life * Math.PI);
        var alpha = p.maxAlpha * env;
        if (alpha < 0.008) continue;

        var x1 = cx + Math.cos(p.a) * p.r;
        var y1 = cy + Math.sin(p.a) * p.r * 0.86;
        var tailAngle = p.a - (p.len / Math.max(p.r, 60));
        var x0 = cx + Math.cos(tailAngle) * p.r;
        var y0 = cy + Math.sin(tailAngle) * p.r * 0.86;

        var grad = ctx.createLinearGradient(x0, y0, x1, y1);
        grad.addColorStop(0, 'rgba(' + p.rgb + ',0)');
        grad.addColorStop(1, 'rgba(' + p.rgb + ',' + alpha.toFixed(3) + ')');

        ctx.strokeStyle = grad;
        ctx.lineWidth = p.width;
        ctx.lineCap = 'round';
        ctx.beginPath();
        ctx.moveTo(x0, y0);
        ctx.lineTo(x1, y1);
        ctx.stroke();
      }
      requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);
  }

  /* 2. Choreographed Scroll Reveals */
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
      }, { rootMargin: '0px 0px -48px 0px', threshold: 0.06 });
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

  /* 4. Interactive DockFlip Simulator */
  var dockSim = document.getElementById('sim-dock');
  if (dockSim) {
    var mode = 'hide';
    var toggled = false;
    var nativeBtn = document.getElementById('sim-dock-native-btn');
    var nativeWins = dockSim.querySelectorAll('.native-win');
    var nativeLog = document.getElementById('sim-dock-native-log');
    if (nativeBtn) {
      nativeBtn.addEventListener('click', function () {
        nativeWins.forEach(function (el) {
          el.classList.remove('is-shaking');
          void el.offsetWidth;
          el.classList.add('is-shaking');
        });
        if (nativeLog) nativeLog.textContent = nativeBtn.getAttribute('data-noop') || 'No action (macOS default)';
      });
    }

    var dfBtn = document.getElementById('sim-dock-df-btn');
    var dfW1 = document.getElementById('sim-df-w1');
    var dfW2 = document.getElementById('sim-df-w2');
    var dfManual = document.getElementById('sim-df-manual');
    var dfLog = document.getElementById('sim-dock-df-log');

    function applyDockState() {
      [dfW1, dfW2, dfManual].forEach(function (el) {
        if (!el) return;
        el.classList.remove('is-hidden', 'is-minimized');
      });
      if (!toggled) {
        if (dfLog) dfLog.textContent = dfBtn.getAttribute('data-ready-' + mode) || 'Ready';
        return;
      }
      if (mode === 'hide') {
        dfW1.classList.add('is-hidden');
        dfW2.classList.add('is-hidden');
        if (dfManual) dfManual.classList.add('is-hidden');
      } else {
        dfW1.classList.add('is-minimized');
        dfW2.classList.add('is-minimized');
      }
      if (dfLog) dfLog.textContent = dfBtn.getAttribute('data-done-' + mode) || 'Toggled';
    }

    if (dfBtn) {
      dfBtn.addEventListener('click', function () {
        dfBtn.classList.remove('is-pulsing');
        toggled = !toggled;
        applyDockState();
      });
    }
    dockSim.querySelectorAll('[data-dock-mode]').forEach(function (pill) {
      pill.addEventListener('click', function () {
        mode = pill.getAttribute('data-dock-mode');
        toggled = false;
        dockSim.querySelectorAll('[data-dock-mode]').forEach(function (p) { p.classList.remove('is-on'); });
        pill.classList.add('is-on');
        applyDockState();
      });
    });
  }

  /* 5. Interactive TopSwitch Simulator */
  var barSim = document.getElementById('sim-menubar');
  if (barSim) {
    var spaceIdx = 1;
    var appIdx = 0;
    var appMode = false;
    var lastWheel = 0;
    var intervalMs = 250;
    var track = document.getElementById('sim-space-track');
    var hud = document.getElementById('sim-cmdtab-hud');
    var pips = barSim.querySelectorAll('.space-pip');
    var apps = barSim.querySelectorAll('.cmdtab-app');
    var statusEl = document.getElementById('sim-bar-status');
    var barZone = document.getElementById('sim-menubar-zone');
    var rangeInterval = document.getElementById('sim-interval');
    var valInterval = document.getElementById('sim-interval-val');
    var rangeDist = document.getElementById('sim-dist');
    var valDist = document.getElementById('sim-dist-val');

    function renderSpaces() {
      if (track) track.style.transform = 'translateX(-' + (spaceIdx * 33.3333) + '%)';
      pips.forEach(function (p, i) { p.classList.toggle('active', i === spaceIdx); });
      if (hud) hud.classList.toggle('is-open', appMode);
      apps.forEach(function (a, i) { a.classList.toggle('selected', i === appIdx); });
      if (statusEl) {
        statusEl.textContent = appMode
          ? (barZone.getAttribute('data-app-label') + ' #' + (appIdx + 1))
          : (barZone.getAttribute('data-space-label') + ' ' + (spaceIdx + 1) + ' / 3');
      }
    }
    function step(dir) {
      if (appMode) {
        appIdx = (appIdx + dir + apps.length) % apps.length;
      } else {
        spaceIdx = Math.max(0, Math.min(2, spaceIdx + dir));
      }
      renderSpaces();
    }
    if (barZone) {
      barZone.addEventListener('wheel', function (e) {
        e.preventDefault();
        var now = Date.now();
        if (now - lastWheel < intervalMs) return;
        lastWheel = now;
        var delta = Math.abs(e.deltaX) > Math.abs(e.deltaY) ? e.deltaX : e.deltaY;
        if (delta !== 0) step(delta > 0 ? 1 : -1);
      }, { passive: false });
    }
    barSim.querySelectorAll('[data-sim-step]').forEach(function (btn) {
      btn.addEventListener('click', function () { step(parseInt(btn.getAttribute('data-sim-step'), 10)); });
    });
    barSim.querySelectorAll('[data-bar-mode]').forEach(function (pill) {
      pill.addEventListener('click', function () {
        appMode = pill.getAttribute('data-bar-mode') === 'apps';
        barSim.querySelectorAll('[data-bar-mode]').forEach(function (p) { p.classList.remove('is-on'); });
        pill.classList.add('is-on');
        renderSpaces();
      });
    });
    if (rangeInterval) {
      rangeInterval.addEventListener('input', function () {
        intervalMs = parseInt(rangeInterval.value, 10);
        if (valInterval) valInterval.textContent = intervalMs + ' ms';
      });
    }
    if (rangeDist) {
      rangeDist.addEventListener('input', function () {
        if (valDist) valDist.textContent = rangeDist.value + ' pt';
      });
    }
    renderSpaces();
  }
})();
</script>"""

GITHUB_SVG = '<svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 .5C5.65.5.5 5.65.5 12c0 5.08 3.29 9.38 7.86 10.9.58.1.79-.25.79-.56v-2.16c-3.2.7-3.87-1.36-3.87-1.36-.52-1.33-1.28-1.68-1.28-1.68-1.05-.72.08-.7.08-.7 1.16.08 1.77 1.19 1.77 1.19 1.03 1.77 2.71 1.26 3.37.96.1-.75.4-1.26.73-1.55-2.55-.29-5.24-1.28-5.24-5.68 0-1.25.45-2.28 1.18-3.08-.12-.29-.51-1.46.11-3.05 0 0 .97-.31 3.17 1.18a11 11 0 0 1 5.78 0c2.2-1.49 3.17-1.18 3.17-1.18.62 1.59.23 2.76.11 3.05.74.8 1.18 1.83 1.18 3.08 0 4.41-2.69 5.39-5.26 5.67.42.36.78 1.07.78 2.16v3.2c0 .31.21.67.8.56A11.51 11.51 0 0 0 23.5 12C23.5 5.65 18.35.5 12 .5Z"/></svg>'
TERMINAL_SVG = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="4 17 10 11 4 5"/><line x1="12" y1="19" x2="20" y2="19"/></svg>'
DOWNLOAD_SVG = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>'
FINDER_ICON_SVG = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M8 9v2M16 9v2M7.5 15.5c1.3 1.3 3 2 4.5 2s3.2-.7 4.5-2"/><path d="M12.5 5c-.7 2.4-1 5.2-.5 8.5h2"/></svg>'
PREVIEW_ICON_SVG = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="4" y="3" width="16" height="18" rx="3"/><line x1="8" y1="9" x2="16" y2="9"/><line x1="8" y1="13" x2="13" y2="13"/></svg>'
MAIL_ICON_SVG = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="5" width="18" height="14" rx="2.5"/><polyline points="3 7 12 13 21 7"/></svg>'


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
  <meta name="theme-color" content="#000000">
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
    return '<div class="ambient-glow" aria-hidden="true"></div>\n<canvas id="flow-canvas" aria-hidden="true"></canvas>'


def render_divider(label: str = "") -> str:
    pill = f'<span class="divider-pill">{esc(label)}</span>' if label else ""
    return f'<div class="divider-wrap" aria-hidden="true"><div class="divider-line"></div>{pill}</div>'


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
    switch_href = f"{prefix}{counterpart_rel.strip('/')}/" if counterpart_rel.strip("/") else f"{prefix}"
    switch_label = "中文" if lang == "en" else "EN"
    switch_lang = "zh-Hans" if lang == "en" else "en"
    repo_url = f"https://github.com/{cfg['owner']}/{cfg['repo']}"

    def current(kind: str) -> str:
        return ' aria-current="page"' if page_kind == kind else ""

    return f"""\
<a class="skip-link" href="#main">{esc(nav['skip'])}</a>
<header class="site-header">
  <div class="nav-shell">
    <a class="brand" href="{home_href}">
      <img src="{prefix}assets/app-icon.png" width="30" height="30" alt="{esc(cfg['app_name'])} icon">
      <span>{esc(cfg['app_name'])}</span>
    </a>
    <nav class="site-nav" aria-label="{esc(nav['aria_label'])}">
      <a class="nav-pill" href="{compare_href}"{current('compare')}>{esc(nav['compare'])}</a>
      <a class="nav-pill" href="{faq_href}"{current('faq')}>{esc(nav['faq'])}</a>
      <a class="nav-pill nav-lang" href="{switch_href}" hreflang="{switch_lang}" title="Switch language">{switch_label}</a>
      <a class="nav-pill nav-icon-btn" href="{esc(repo_url)}" aria-label="GitHub">{GITHUB_SVG}</a>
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
        left_title = "macOS 原生行为" if is_zh else "macOS Default"
        left_badge = "无响应" if is_zh else "no response"
        left_hint = "点一下高亮的预览图标试试" if is_zh else "Click the highlighted Preview icon"
        left_noop = "没有任何变化（macOS 默认行为）" if is_zh else "Nothing happens (macOS default)"
        right_title = "开启 DockFlip" if is_zh else "With DockFlip"
        right_badge = "即时收放" if is_zh else "instant toggle"
        r_hide = "已隐藏全部窗口 · 程序坞零缩略图" if is_zh else "All windows hidden · 0 thumbnails"
        r_min = "已最小化当前桌面窗口" if is_zh else "Minimized current Space windows"
        r_smart = "收起 2 窗 · 手动最小化窗保持不动" if is_zh else "Minimized 2 · manual window untouched"
        rd_hide = "点按图标：隐藏或一键还原" if is_zh else "Click Preview: hide or restore"
        rd_min = "点按图标：最小化全部" if is_zh else "Click Preview: minimize all"
        rd_smart = "点按图标：仅收放可见组" if is_zh else "Click Preview: toggle visible group"
        m_hide = "隐藏应用" if is_zh else "Hide App"
        m_min = "最小化" if is_zh else "Minimize"
        m_smart = "智能收起" if is_zh else "Smart Minimize"
        w_manual_lbl = "已手动最小化的窗口" if is_zh else "Manually minimized"
        w_manual_tag = "保持原状" if is_zh else "untouched"
        return f"""\
      <div class="sim-grid" id="sim-dock">
        <div class="sim-card sim-card-muted">
          <div class="sim-head">
            <span class="sim-title">{esc(left_title)}</span>
            <span class="sim-status"><span class="dot"></span>{esc(left_badge)}</span>
          </div>
          <div class="sim-stage">
            <div class="mini-bar"><span> Preview</span><span>Desktop 1</span></div>
            <div class="mini-desktop">
              <div class="mini-win-stack">
                <div class="mini-win w1 native-win">
                  <div class="win-lights"><span></span><span></span><span></span></div>
                  <div class="win-bar-sk"></div><div class="win-bar-sk short"></div>
                  <div class="win-tag">Spec.pdf</div>
                </div>
                <div class="mini-win w2 native-win">
                  <div class="win-lights"><span></span><span></span><span></span></div>
                  <div class="win-bar-sk"></div><div class="win-bar-sk short"></div>
                  <div class="win-tag">Draft.pdf · active</div>
                </div>
              </div>
            </div>
            <div class="mini-dock">
              <span class="dock-btn dock-ico-finder" aria-hidden="true">{FINDER_ICON_SVG}</span>
              <button class="dock-btn active-app" id="sim-dock-native-btn" type="button" data-noop="{esc(left_noop)}" title="{esc(left_hint)}" aria-label="Preview (macOS default)">{PREVIEW_ICON_SVG}</button>
              <span class="dock-btn dock-ico-mail" aria-hidden="true">{MAIL_ICON_SVG}</span>
            </div>
          </div>
          <div class="sim-foot">
            <span class="sim-hint" id="sim-dock-native-log">{esc(left_hint)}</span>
          </div>
        </div>

        <div class="sim-card sim-card-active">
          <div class="sim-head">
            <span class="sim-title">{esc(right_title)}</span>
            <span class="sim-status"><span class="dot dot-live"></span>{esc(right_badge)}</span>
          </div>
          <div class="sim-stage">
            <div class="mini-bar"><span> Preview</span><span>Desktop 1</span></div>
            <div class="mini-desktop">
              <div class="mini-win-stack">
                <div class="mini-win w1" id="sim-df-w1">
                  <div class="win-lights"><span></span><span></span><span></span></div>
                  <div class="win-bar-sk"></div><div class="win-bar-sk short"></div>
                  <div class="win-tag">Spec.pdf</div>
                </div>
                <div class="mini-win w2" id="sim-df-w2">
                  <div class="win-lights"><span></span><span></span><span></span></div>
                  <div class="win-bar-sk"></div><div class="win-bar-sk short"></div>
                  <div class="win-tag">Draft.pdf · active</div>
                </div>
                <div class="mini-win w-manual" id="sim-df-manual">
                  <span class="win-tag">{esc(w_manual_lbl)}</span>
                  <span class="manual-badge">✓ {esc(w_manual_tag)}</span>
                </div>
              </div>
            </div>
            <div class="mini-dock">
              <span class="dock-btn dock-ico-finder" aria-hidden="true">{FINDER_ICON_SVG}</span>
              <button class="dock-btn active-app is-pulsing" id="sim-dock-df-btn" type="button"
                aria-label="Preview (With DockFlip)"
                data-ready-hide="{esc(rd_hide)}" data-done-hide="{esc(r_hide)}"
                data-ready-min="{esc(rd_min)}" data-done-min="{esc(r_min)}"
                data-ready-smart="{esc(rd_smart)}" data-done-smart="{esc(r_smart)}">{PREVIEW_ICON_SVG}</button>
              <span class="dock-btn dock-ico-mail" aria-hidden="true">{MAIL_ICON_SVG}</span>
            </div>
          </div>
          <div class="sim-foot">
            <span class="sim-hint" id="sim-dock-df-log">{esc(rd_hide)}</span>
            <div class="mode-pills" role="group" aria-label="Click mode">
              <button class="mode-pill is-on" type="button" data-dock-mode="hide">{esc(m_hide)}</button>
              <button class="mode-pill" type="button" data-dock-mode="min">{esc(m_min)}</button>
              <button class="mode-pill" type="button" data-dock-mode="smart">{esc(m_smart)}</button>
            </div>
          </div>
        </div>
      </div>"""

    # TopSwitch live interactive menu-bar simulator
    left_title = "窗口内滚动（防误切保护）" if is_zh else "Inside a Window (Scroll Guard)"
    left_badge = "保持滚原窗口" if is_zh else "guarded"
    left_hint = "在下方列表滚动：指针飘上顶栏也不误切" if is_zh else "Scroll below: drifting upward never misfires"
    right_title = "开启 TopSwitch · 顶栏任意位置滚动" if is_zh else "With TopSwitch · Scroll the Top Bar"
    bar_prompt = "在此顶栏直接滚动滚轮 / 双指滑动" if is_zh else "Scroll wheel or swipe right here"
    sp_lbl = "桌面" if is_zh else "Space"
    app_lbl = "⌘Tab 选中应用" if is_zh else "⌘Tab App"
    mode_sp = "切桌面" if is_zh else "Spaces"
    mode_ap = "⌥ 切应用" if is_zh else "⌥ Apps"
    p_int = "滚轮间隔" if is_zh else "Wheel interval"
    p_dist = "触控板距离" if is_zh else "Swipe distance"
    rows_html = "\n".join(
        f'<div class="scroll-row"><span>{i:02d}</span><span class="scroll-row-bar"></span></div>'
        for i in range(1, 15)
    )
    return f"""\
      <div class="sim-grid" id="sim-menubar">
        <div class="sim-card sim-card-muted">
          <div class="sim-head">
            <span class="sim-title">{esc(left_title)}</span>
            <span class="sim-status"><span class="dot"></span>{esc(left_badge)}</span>
          </div>
          <div class="sim-stage">
            <div class="mini-bar"><span> Safari</span><span>Desktop 2</span></div>
            <div class="mini-desktop">
              <div class="scroll-feed" tabindex="0" aria-label="Scroll guard demo list">
{rows_html}
              </div>
            </div>
          </div>
          <div class="sim-foot">
            <span class="sim-hint">{esc(left_hint)}</span>
          </div>
        </div>

        <div class="sim-card sim-card-active">
          <div class="sim-head">
            <span class="sim-title">{esc(right_title)}</span>
            <span class="sim-status"><span class="dot dot-live"></span><span id="sim-bar-status">{esc(sp_lbl)} 2 / 3</span></span>
          </div>
          <div class="sim-stage">
            <div class="mini-bar mini-bar-interactive" id="sim-menubar-zone" data-space-label="{esc(sp_lbl)}" data-app-label="{esc(app_lbl)}">
              <span> {esc(bar_prompt)}</span>
              <span class="mini-spaces-dots"><span class="space-pip"></span><span class="space-pip active"></span><span class="space-pip"></span></span>
            </div>
            <div class="mini-desktop">
              <div class="space-track" id="sim-space-track">
                <div class="space-slide"><div class="space-card space-card-1"><div class="win-lights"><span></span><span></span><span></span></div><div class="win-tag">Desktop 1 · Mail &amp; Calendar</div><div class="win-bar-sk short"></div></div></div>
                <div class="space-slide"><div class="space-card space-card-2"><div class="win-lights"><span></span><span></span><span></span></div><div class="win-tag">Desktop 2 · Code &amp; Terminal</div><div class="win-bar-sk"></div></div></div>
                <div class="space-slide"><div class="space-card space-card-3"><div class="win-lights"><span></span><span></span><span></span></div><div class="win-tag">Desktop 3 · Docs &amp; Design</div><div class="win-bar-sk short"></div></div></div>
              </div>
              <div class="cmdtab-hud" id="sim-cmdtab-hud">
                <div class="win-tag">Native ⌘Tab Switcher</div>
                <div class="cmdtab-row">
                  <span class="cmdtab-app selected">Code</span>
                  <span class="cmdtab-app">Web</span>
                  <span class="cmdtab-app">Term</span>
                  <span class="cmdtab-app">Mail</span>
                </div>
              </div>
            </div>
            <div style="display:flex; justify-content:space-between; align-items:center; gap:8px;">
              <div class="mode-pills">
                <button class="mode-pill is-on" type="button" data-bar-mode="spaces">{esc(mode_sp)}</button>
                <button class="mode-pill" type="button" data-bar-mode="apps">{esc(mode_ap)}</button>
              </div>
              <div class="mode-pills">
                <button class="mode-pill" type="button" data-sim-step="-1" aria-label="Previous">←</button>
                <button class="mode-pill" type="button" data-sim-step="1" aria-label="Next">→</button>
              </div>
            </div>
          </div>
          <div class="sim-foot">
            <div class="param-bar">
              <div class="param-item">
                <label for="sim-interval">{esc(p_int)} <span id="sim-interval-val">250 ms</span></label>
                <input id="sim-interval" type="range" min="120" max="450" step="10" value="250">
              </div>
              <div class="param-item">
                <label for="sim-dist">{esc(p_dist)} <span id="sim-dist-val">22 pt</span></label>
                <input id="sim-dist" type="range" min="12" max="44" step="2" value="22">
              </div>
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

    s02_rows = "\n".join(
        f'          <div class="spec-row"><dt>{esc(r["k"])}</dt><dd>{render_inline(r["v"])}</dd></div>'
        for r in mos["s02_rows"]
    )
    s03_rows = "\n".join(
        f'          <div class="spec-row"><dt>{esc(r["k"])}</dt><dd>{render_inline(r["v"])}</dd></div>'
        for r in mos["s03_rows"]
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

    brush_svg = '<svg class="hero-brush" viewBox="0 0 220 22" preserveAspectRatio="none" aria-hidden="true"><path d="M4 15 Q 62 5, 118 14 T 216 11"/></svg>'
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
      <div class="hero-pill">
        <img src="{prefix}assets/app-icon.png" width="20" height="20" alt="">
        <span>{esc(mos['hero_pill'])}</span>
      </div>
      <h1 class="hero-title">
        {esc(mos['hero_line1'])}<br>
        {esc(mos['hero_line2_pre'])}<span class="underline-wrap">{esc(mos['hero_line2_accent'])}{brush_svg}</span>{esc(mos['hero_line2_post'])}
      </h1>
      <p class="hero-lead">{render_inline(mos['hero_lead'])}</p>
      <div class="cta-row" id="install">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{DOWNLOAD_SVG}<span>{esc(mos['cta_primary'])}</span></a>
        <button class="btn btn-secondary btn-brew" type="button" data-open-brew>{TERMINAL_SVG}<span>{esc(loc['cta_brew'])}</span></button>
        <a class="btn-ghost-link" href="{esc(repo_url)}">{GITHUB_SVG}<span>GitHub ↗</span></a>
      </div>
      <p class="hero-meta">{esc(mos['hero_meta'])}</p>
      <a class="scroll-cue" href="#feel">{esc(mos['scroll_cue'])}</a>
    </div>
  </section>

  {render_divider(mos['divider_01'])}

  <section class="section section-primary" id="feel" aria-labelledby="s01-heading" data-reveal>
    <div class="container">
      {render_eyebrow('01', mos['s01_eyebrow'])}
      <h2 id="s01-heading">{esc(mos['s01_title'])}</h2>
      <p class="section-lead">{render_inline(mos['s01_body'])}</p>
{render_simulator(cfg, lang)}
    </div>
  </section>

  {render_divider()}

  <section class="section section-primary" aria-labelledby="s02-heading" data-reveal>
    <div class="container">
      <div class="split-grid">
        <div class="col-media">
          <div class="bezel-wrap">
            <div class="bezel-halo" aria-hidden="true"></div>
            <div class="bezel-frame">
              <img src="{prefix}assets/{esc(mos['s02_img'])}" width="{mos['s02_w']}" height="{mos['s02_h']}" alt="{esc(mos['s02_alt'])}" loading="lazy" decoding="async">
            </div>
          </div>
        </div>
        <div class="col-copy">
          {render_eyebrow('02', mos['s02_eyebrow'])}
          <h2 class="split-h2" id="s02-heading">{esc(mos['s02_title'])}</h2>
          <p class="section-lead" style="margin-bottom:0;">{render_inline(mos['s02_body'])}</p>
          <dl class="spec-dl">
{s02_rows}
          </dl>
        </div>
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section section-primary" aria-labelledby="s03-heading" data-reveal>
    <div class="container">
      <div class="split-grid split-flip">
        <div class="col-copy">
          {render_eyebrow('03', mos['s03_eyebrow'])}
          <h2 class="split-h2" id="s03-heading">{esc(mos['s03_title'])}</h2>
          <p class="section-lead" style="margin-bottom:0;">{render_inline(mos['s03_body'])}</p>
          <dl class="spec-dl">
{s03_rows}
          </dl>
          <div class="teal-pill">
            <span class="teal-chip">{esc(mos['s03_chip'])}</span>
            <span>{esc(mos['s03_chip_note'])}</span>
          </div>
        </div>
        <div class="col-media">
          <div class="bezel-wrap">
            <div class="bezel-halo" aria-hidden="true"></div>
            <div class="bezel-frame">
              <img src="{prefix}assets/{esc(mos['s03_img'])}" width="{mos['s03_w']}" height="{mos['s03_h']}" alt="{esc(mos['s03_alt'])}" loading="lazy" decoding="async">
            </div>
          </div>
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

  {render_divider()}

  <section class="closing-cta" data-reveal>
    <div class="container">
      <h2>{esc(mos['closing_line1'])}<br>{esc(mos['closing_line2'])}</h2>
      <div class="cta-row">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{DOWNLOAD_SVG}<span>{esc(mos['cta_primary'])}</span></a>
        <button class="btn btn-secondary btn-brew" type="button" data-open-brew>{TERMINAL_SVG}<span>{esc(loc['cta_brew'])}</span></button>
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
        '          <tr' + (' class="highlight-row"' if idx == 0 else '') + '>'
        + "".join(f"<td>{render_inline(cell)}</td>" for cell in row)
        + "</tr>"
        for idx, row in enumerate(cmp_page["rows"])
    )
    scenarios_html = "\n".join(
        f'        <article class="obs-card"><h3>{esc(s["title"])}</h3><p>{render_inline(s["body"])}</p></article>'
        for s in cmp_page["scenarios"]
    )
    faqs_html = "\n".join(
        f'        <article class="faq-item"><h3>{esc(item["q"])}</h3>{"".join(f"<p>{render_inline(p)}</p>" for p in item["a"])}</article>'
        for item in cmp_page["faqs"]
    )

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
      {render_eyebrow('01', 'MATRIX')}
      <h2 class="split-h2" id="matrix-heading">{esc(cmp_page['matrix_title'])}</h2>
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

  {render_divider()}

  <section class="section" aria-labelledby="choose-heading">
    <div class="container">
      {render_eyebrow('02', 'VERDICT')}
      <h2 class="split-h2" id="choose-heading">{esc(cmp_page['choose_title'])}</h2>
      <div class="card-grid-2">
{scenarios_html}
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section" aria-labelledby="compare-faq-heading">
    <div class="container">
      {render_eyebrow('03', 'FAQ')}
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
    <div class="container">
      <nav class="breadcrumb" aria-label="Breadcrumb">
        <a href="{home_href}">{esc(cfg['app_name'])}</a><span>/</span><span>{esc(loc['nav']['faq'])}</span>
      </nav>
      <h1>{esc(faq_page['h1'])}</h1>
      <p class="hero-lead">{render_inline(faq_page['lead'])}</p>
    </div>
  </section>

  <section class="section">
    <div class="container">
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
        ths = "".join(f'<th scope="col">{esc(h)}</th>' for h in t["headers"])
        trs = "\n".join(
            '            <tr' + (' class="highlight-row"' if idx == 0 else '') + '>'
            + "".join(f"<td>{render_inline(c)}</td>" for c in row)
            + "</tr>"
            for idx, row in enumerate(t["rows"])
        )
        table_block = f"""\
  {render_divider()}
  <section class="section" aria-labelledby="guide-table">
    <div class="container">
      {render_eyebrow('02', 'COMPARISON')}
      <h2 class="split-h2" id="guide-table">{esc(t['title'])}</h2>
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
    <div class="container">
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
    <div class="container">
      {render_eyebrow('01', 'SETUP')}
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
    <div class="container">
      {render_eyebrow('03', 'DETAILS')}
      <h2 class="split-h2" id="deep-dive">{esc(guide['deep_dive_title'])}</h2>
      <div class="card-grid-2">
{sections_html}
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section" aria-labelledby="guide-faq">
    <div class="container">
      {render_eyebrow('04', 'FAQ')}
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
    <div class="container">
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

  <section class="section">
    <div class="container">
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
  <meta name="theme-color" content="#000000">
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
            "background_color": "#000000",
            "theme_color": "#000000",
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
