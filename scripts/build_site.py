#!/usr/bin/env python3
"""SSOT static website, JSON-LD, sitemap.xml, Atom feed, .md mirrors, and llms.txt generator.

Visual system inspired by Mos (mos.caldis.me): pure-black obsidian canvas (#000),
ambient flow-field canvas, subtle film grain, floating frosted-glass navbar,
editorial Syne + Space Grotesk + IBM Plex Mono + PingFang SC typography, hand-drawn
SVG hero underline, interactive Section 01 live simulator, dark metallic macOS window
bezels with atmospheric halos, Homebrew modal, and full SEO/GEO machine readability.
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
  --bg1: #090909;
  --fg0: rgba(255, 255, 255, 0.94);
  --fg1: rgba(255, 255, 255, 0.68);
  --fg2: rgba(255, 255, 255, 0.56);
  --fg3: rgba(255, 255, 255, 0.46);
  --border: rgba(255, 255, 255, 0.10);
  --border-soft: rgba(255, 255, 255, 0.07);
  --surface: rgba(0, 0, 0, 0.78);
  --glass: rgba(10, 11, 14, 0.58);
  --teal: #2ec8b0;
  --teal-ink: #082420;
  --amber: #fcbb00;
  --font-cjk: "PingFang SC", "PingFang TC", "Hiragino Sans GB", "Microsoft YaHei", sans-serif;
  --font-display: "Syne", var(--font-cjk), -apple-system, BlinkMacSystemFont, system-ui, sans-serif;
  --font-body: "Space Grotesk", var(--font-cjk), -apple-system, BlinkMacSystemFont, system-ui, sans-serif;
  --font-mono: "IBM Plex Mono", ui-monospace, "SF Mono", SFMono-Regular, Menlo, Consolas, monospace;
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
  line-height: 1.7;
  overflow-x: hidden;
  -webkit-font-smoothing: antialiased;
  -moz-osx-font-smoothing: grayscale;
}

::selection {
  background: rgba(255, 255, 255, 0.16);
  color: #ffffff;
}

/* Top ambient glow + subtle film-grain scanlines (Mos signature) */
.ambient-glow {
  position: fixed;
  inset: 0;
  z-index: 0;
  pointer-events: none;
  background: radial-gradient(120% 80% at 50% -8%, rgba(58, 60, 72, 0.24), transparent 56%);
}

#flow-canvas {
  position: fixed;
  inset: 0;
  width: 100%;
  height: 100%;
  z-index: 0;
  pointer-events: none;
  opacity: 0.72;
}

body::before {
  content: "";
  position: fixed;
  inset: 0;
  z-index: 1;
  pointer-events: none;
  opacity: 0.06;
  mix-blend-mode: overlay;
  background-image:
    repeating-linear-gradient(0deg, rgba(255, 255, 255, 0.05) 0 1px, transparent 2px 4px),
    repeating-linear-gradient(90deg, rgba(255, 255, 255, 0.035) 0 1px, transparent 2px 5px);
}

.site-header, main, .site-footer, .modal-backdrop {
  position: relative;
  z-index: 2;
}

img, svg { max-width: 100%; height: auto; display: block; }
a { color: rgba(255, 255, 255, 0.88); text-decoration: none; transition: color 0.15s ease, opacity 0.15s ease; }
a:hover { color: #ffffff; }
a:focus-visible, button:focus-visible, input:focus-visible {
  outline: 2px solid var(--amber);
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
  max-width: 1024px;
  margin: 0 auto;
  padding: 0 24px;
}

/* Floating Glass Navbar (Mos exact proportions) */
.site-header {
  position: fixed;
  top: 0;
  left: 0;
  right: 0;
  z-index: 60;
  padding: 16px 16px 0;
  pointer-events: none;
}

.nav-shell {
  pointer-events: auto;
  max-width: 1152px;
  margin: 0 auto;
  min-height: 62px;
  padding: 10px 18px;
  border-radius: 16px;
  background: var(--glass);
  backdrop-filter: blur(24px) saturate(160%);
  -webkit-backdrop-filter: blur(24px) saturate(160%);
  border: 1px solid rgba(255, 255, 255, 0.07);
  box-shadow: 0 1px 0 rgba(255, 255, 255, 0.06) inset, 0 12px 40px -16px rgba(0, 0, 0, 0.82);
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
  font-size: 22px;
  font-weight: 600;
  letter-spacing: -0.02em;
  line-height: 1.02;
}
.brand:hover { color: #ffffff; opacity: 0.92; }
.brand img {
  width: 34px;
  height: 34px;
  border-radius: 9px;
  box-shadow: 0 4px 14px rgba(0, 0, 0, 0.5);
}

.site-nav {
  display: flex;
  align-items: center;
  gap: 7px;
  flex-wrap: wrap;
}

.nav-pill {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 6px;
  height: 38px;
  padding: 0 13px;
  border-radius: 11px;
  background: rgba(255, 255, 255, 0.04);
  border: 1px solid rgba(255, 255, 255, 0.06);
  color: rgba(255, 255, 255, 0.76);
  font-family: var(--font-mono);
  font-size: 12px;
  font-weight: 500;
  letter-spacing: 0.01em;
  transition: background-color 0.16s ease, border-color 0.16s ease, color 0.16s ease;
}
.nav-pill:hover,
.nav-pill[aria-current="page"] {
  background: rgba(255, 255, 255, 0.09);
  border-color: rgba(255, 255, 255, 0.16);
  color: #ffffff;
}

.nav-icon-btn {
  width: 38px;
  padding: 0;
}

/* Hero (Mos full-viewport monumental editorial stage) */
.hero {
  min-height: 100dvh;
  display: flex;
  flex-direction: column;
  justify-content: center;
  padding: 136px 0 64px;
}

.hero-subpage {
  min-height: auto;
  padding: 132px 0 42px;
}

.hero-title {
  margin: 0;
  font-family: var(--font-display);
  font-size: clamp(3.0rem, 7.2vw, 94px);
  font-weight: 700;
  line-height: 1.03;
  letter-spacing: -0.03em;
  color: #ffffff;
  max-width: 900px;
}

html[lang="zh-Hans"] .hero-title {
  font-size: clamp(2.6rem, 6.2vw, 82px);
  line-height: 1.12;
  letter-spacing: -0.02em;
}

.hero-subpage h1 {
  margin: 0 0 18px;
  font-family: var(--font-display);
  font-size: clamp(2.1rem, 4.4vw, 54px);
  font-weight: 700;
  line-height: 1.08;
  letter-spacing: -0.025em;
  color: #ffffff;
  max-width: 860px;
}

.underline-wrap {
  position: relative;
  display: inline-block;
  white-space: nowrap;
}

.hero-brush {
  position: absolute;
  left: -2%;
  right: -2%;
  bottom: -0.11em;
  width: 104%;
  height: 0.22em;
  pointer-events: none;
  overflow: visible;
}

.hero-brush path {
  fill: none;
  stroke: rgba(255, 255, 255, 0.92);
  stroke-width: 2.6;
  stroke-linecap: round;
  stroke-dasharray: 260;
  stroke-dashoffset: 260;
  animation: mosStrokeIn 0.55s cubic-bezier(0.22, 1, 0.36, 1) 0.05s forwards;
}

@keyframes mosStrokeIn {
  to { stroke-dashoffset: 0; }
}

.hero-lead {
  margin: 30px 0 0;
  max-width: 660px;
  font-size: clamp(16px, 1.55vw, 18.5px);
  line-height: 1.72;
  color: var(--fg1);
}
.hero-lead strong { color: rgba(255, 255, 255, 0.94); font-weight: 600; }

.cta-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 12px;
  margin-top: 34px;
}

.btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 9px;
  height: 52px;
  padding: 0 24px;
  border-radius: 15px;
  font-family: var(--font-body);
  font-size: 15px;
  font-weight: 600;
  letter-spacing: 0.015em;
  cursor: pointer;
  border: 1px solid transparent;
  transition: transform 0.15s ease, background-color 0.16s ease, border-color 0.16s ease, box-shadow 0.16s ease;
}
.btn:hover { transform: translateY(-1px); }

.btn-primary {
  background: linear-gradient(180deg, #ffffff 0%, rgba(255, 255, 255, 0.86) 100%);
  color: #000000;
  box-shadow: 0 22px 70px rgba(0, 0, 0, 0.85), inset 0 1px rgba(255, 255, 255, 0.9);
}
.btn-primary:hover {
  color: #000000;
  background: linear-gradient(180deg, #ffffff 0%, rgba(255, 255, 255, 0.94) 100%);
}

.btn-secondary {
  background: rgba(255, 255, 255, 0.05);
  border-color: rgba(255, 255, 255, 0.13);
  color: rgba(255, 255, 255, 0.88);
  backdrop-filter: blur(12px);
}
.btn-secondary:hover {
  background: rgba(255, 255, 255, 0.10);
  border-color: rgba(255, 255, 255, 0.24);
  color: #ffffff;
}

.hero-meta {
  margin: 18px 0 0;
  font-family: var(--font-mono);
  font-size: 12px;
  color: var(--fg2);
  letter-spacing: 0.02em;
}

.scroll-cue {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  margin-top: 54px;
  font-family: var(--font-mono);
  font-size: 11px;
  letter-spacing: 0.26em;
  text-transform: uppercase;
  color: var(--fg3);
}
.scroll-cue:hover { color: var(--fg1); }

/* Fading SVG Hairline Divider (Mos exact signature) */
.divider-wrap {
  position: relative;
  margin: 44px auto;
  max-width: 1024px;
  padding: 0 24px;
  display: flex;
  align-items: center;
  justify-content: center;
}

.divider-line {
  width: 100%;
  height: 1px;
  background: linear-gradient(90deg, transparent 0%, rgba(255, 255, 255, 0.28) 50%, transparent 100%);
}

.divider-pill {
  position: absolute;
  padding: 4px 14px;
  border-radius: 999px;
  background: rgba(0, 0, 0, 0.78);
  backdrop-filter: blur(8px);
  border: 1px solid rgba(255, 255, 255, 0.08);
  font-family: var(--font-mono);
  font-size: 10px;
  letter-spacing: 0.28em;
  text-transform: uppercase;
  color: var(--fg2);
}

/* Numbered Editorial Sections (01, 02, 03, 04...) */
.section {
  padding: 44px 0;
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
  letter-spacing: 0.28em;
  color: rgba(255, 255, 255, 0.56);
}

.eyebrow-rule {
  width: 40px;
  height: 1px;
  background: linear-gradient(90deg, rgba(255, 255, 255, 0.34), transparent);
}

.eyebrow-label {
  font-family: var(--font-mono);
  font-size: 10.5px;
  letter-spacing: 0.28em;
  text-transform: uppercase;
  color: rgba(255, 255, 255, 0.38);
}

h2 {
  margin: 0 0 16px;
  font-family: var(--font-display);
  font-size: clamp(2.0rem, 4.4vw, 56px);
  font-weight: 700;
  line-height: 0.98;
  letter-spacing: -0.02em;
  color: #ffffff;
}

html[lang="zh-Hans"] h2 {
  font-size: clamp(1.85rem, 3.8vw, 48px);
  line-height: 1.16;
}

.split-h2 {
  font-size: clamp(1.85rem, 3.6vw, 46px);
}

h3 {
  margin: 0 0 8px;
  font-family: var(--font-display);
  font-size: 1.15rem;
  font-weight: 600;
  color: #ffffff;
  letter-spacing: -0.01em;
}

.section-lead {
  margin: 0 0 28px;
  max-width: 600px;
  font-size: 16px;
  line-height: 1.72;
  color: var(--fg1);
}
.section-lead strong { color: #ffffff; }

/* Section 01: Interactive Dual-Card Simulator (Mos Section 01 craft) */
.sim-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 18px;
}

.sim-card {
  position: relative;
  border-radius: 20px;
  background: rgba(0, 0, 0, 0.80);
  border: 1px solid rgba(255, 255, 255, 0.09);
  box-shadow: 0 20px 60px -24px rgba(0, 0, 0, 0.92), inset 0 1px 0 rgba(255, 255, 255, 0.05);
  overflow: hidden;
  display: flex;
  flex-direction: column;
}

.sim-card-active {
  border-color: rgba(255, 255, 255, 0.16);
}

.sim-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 14px 18px;
  border-bottom: 1px solid rgba(255, 255, 255, 0.07);
}

.sim-title {
  font-family: var(--font-body);
  font-size: 14px;
  font-weight: 600;
  color: rgba(255, 255, 255, 0.90);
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
  background: rgba(255, 255, 255, 0.30);
}
.dot-live {
  background: var(--teal);
  box-shadow: 0 0 10px rgba(46, 200, 176, 0.75);
}

.sim-stage {
  position: relative;
  padding: 18px;
  min-height: 274px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  background:
    radial-gradient(80% 70% at 50% 0%, rgba(255, 255, 255, 0.045), transparent 70%),
    #070709;
}

.sim-foot {
  padding: 13px 18px;
  border-top: 1px solid rgba(255, 255, 255, 0.07);
  background: rgba(255, 255, 255, 0.02);
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 10px;
}

.sim-hint {
  font-family: var(--font-mono);
  font-size: 11.5px;
  color: var(--fg2);
}

/* Mini macOS Desktop inside Simulator */
.mini-bar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  height: 28px;
  padding: 0 12px;
  border-radius: 8px;
  background: rgba(255, 255, 255, 0.06);
  border: 1px solid rgba(255, 255, 255, 0.08);
  font-family: var(--font-mono);
  font-size: 11px;
  color: rgba(255, 255, 255, 0.78);
  user-select: none;
  transition: background-color 0.15s ease, border-color 0.15s ease;
}
.mini-bar-interactive {
  cursor: ns-resize;
}
.mini-bar-interactive:hover {
  background: rgba(46, 200, 176, 0.14);
  border-color: rgba(46, 200, 176, 0.45);
  color: #ffffff;
}

.mini-spaces-dots {
  display: inline-flex;
  align-items: center;
  gap: 5px;
}
.space-pip {
  width: 18px;
  height: 5px;
  border-radius: 99px;
  background: rgba(255, 255, 255, 0.18);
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
  min-height: 176px;
  border-radius: 12px;
  border: 1px solid rgba(255, 255, 255, 0.07);
  background: #0d0d10;
  overflow: hidden;
  padding: 12px;
}

.mini-win-stack {
  position: relative;
  width: 100%;
  height: 152px;
}

.mini-win {
  position: absolute;
  border-radius: 10px;
  background: linear-gradient(180deg, #222227, #16161a);
  border: 1px solid rgba(255, 255, 255, 0.12);
  box-shadow: 0 12px 26px rgba(0, 0, 0, 0.55);
  padding: 8px 10px;
  transition: transform 0.32s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.28s ease;
}
.mini-win.w1 { left: 6px; top: 4px; width: 58%; height: 84px; z-index: 2; }
.mini-win.w2 { right: 6px; top: 20px; width: 56%; height: 84px; z-index: 3; }
.mini-win.w-manual {
  left: 6px;
  right: 6px;
  bottom: 2px;
  width: auto;
  height: 30px;
  z-index: 1;
  opacity: 0.78;
  border-style: dashed;
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 0 10px;
  box-shadow: none;
}
.mini-win.is-hidden {
  opacity: 0;
  transform: scale(0.92);
  pointer-events: none;
}
.mini-win.is-minimized {
  opacity: 0;
  transform: translateY(72px) scale(0.32);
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

.win-lights {
  display: flex;
  gap: 5px;
  margin-bottom: 8px;
}
.win-lights span {
  width: 7px;
  height: 7px;
  border-radius: 50%;
  background: rgba(255, 255, 255, 0.22);
}
.win-bar-sk {
  height: 6px;
  border-radius: 99px;
  background: rgba(255, 255, 255, 0.12);
  margin-bottom: 6px;
}
.win-bar-sk.short { width: 56%; opacity: 0.65; }
.win-tag {
  font-family: var(--font-mono);
  font-size: 10px;
  color: rgba(255, 255, 255, 0.56);
}

/* Mini Dock */
.mini-dock {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  margin: 0 auto;
  padding: 6px 12px;
  border-radius: 14px;
  background: rgba(255, 255, 255, 0.07);
  border: 1px solid rgba(255, 255, 255, 0.12);
}
.dock-btn {
  position: relative;
  width: 34px;
  height: 34px;
  border-radius: 9px;
  border: 1px solid rgba(255, 255, 255, 0.12);
  background: rgba(255, 255, 255, 0.08);
  color: #ffffff;
  font-family: var(--font-mono);
  font-size: 12px;
  font-weight: 600;
  cursor: pointer;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  transition: transform 0.14s ease, background-color 0.15s ease, border-color 0.15s ease;
}
.dock-btn:hover { transform: translateY(-2px); background: rgba(255, 255, 255, 0.16); }
.dock-btn.active-app {
  background: linear-gradient(180deg, #ffffff, rgba(255, 255, 255, 0.82));
  color: #000000;
  border-color: #ffffff;
}
.dock-btn.active-app::after {
  content: "";
  position: absolute;
  bottom: -5px;
  width: 4px;
  height: 4px;
  border-radius: 50%;
  background: #ffffff;
}

.mode-pills {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
}
.mode-pill {
  padding: 4px 10px;
  border-radius: 999px;
  border: 1px solid rgba(255, 255, 255, 0.12);
  background: rgba(255, 255, 255, 0.04);
  color: var(--fg1);
  font-family: var(--font-mono);
  font-size: 11px;
  cursor: pointer;
  transition: all 0.15s ease;
}
.mode-pill.is-on {
  background: #ffffff;
  color: #000000;
  border-color: #ffffff;
  font-weight: 600;
}

/* TopSwitch Simulator Viewport */
.space-track {
  display: flex;
  width: 300%;
  height: 132px;
  transition: transform 0.34s cubic-bezier(0.22, 1, 0.36, 1);
}
.space-slide {
  width: 33.3333%;
  padding: 6px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
}
.space-card {
  height: 100%;
  border-radius: 10px;
  background: linear-gradient(180deg, #1d1d22, #121216);
  border: 1px solid rgba(255, 255, 255, 0.10);
  padding: 12px 14px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
}
.cmdtab-hud {
  position: absolute;
  inset: 14px;
  border-radius: 12px;
  background: rgba(14, 15, 20, 0.92);
  backdrop-filter: blur(18px);
  border: 1px solid rgba(255, 255, 255, 0.16);
  display: none;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 10px;
  z-index: 6;
}
.cmdtab-hud.is-open { display: flex; }
.cmdtab-row {
  display: flex;
  gap: 8px;
}
.cmdtab-app {
  width: 42px;
  height: 42px;
  border-radius: 10px;
  border: 1px solid rgba(255, 255, 255, 0.10);
  background: rgba(255, 255, 255, 0.05);
  color: rgba(255, 255, 255, 0.72);
  font-family: var(--font-mono);
  font-size: 11px;
  display: flex;
  align-items: center;
  justify-content: center;
}
.cmdtab-app.selected {
  background: #ffffff;
  color: #000000;
  border-color: #ffffff;
  font-weight: 700;
  transform: scale(1.06);
}

.scroll-feed {
  height: 132px;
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
  background: rgba(255, 255, 255, 0.10);
}

/* Mos-style hairline range sliders */
.param-bar {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 14px;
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
.param-item label span { color: rgba(255, 255, 255, 0.86); }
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
  box-shadow: 0 0 12px rgba(255, 255, 255, 0.55);
  cursor: pointer;
}

/* Sections 02 & 03: Asymmetric 12-Col Dark-Bezel macOS Showcases (Mos exact aesthetic) */
.split-grid {
  display: grid;
  grid-template-columns: repeat(12, minmax(0, 1fr));
  gap: 36px;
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
  inset: -28px;
  border-radius: 36px;
  background: radial-gradient(55% 55% at 50% 45%, rgba(122, 122, 134, 0.30), rgba(64, 64, 72, 0.12) 58%, transparent 78%);
  filter: blur(48px);
  pointer-events: none;
  z-index: 0;
}
.bezel-frame {
  position: relative;
  z-index: 1;
  padding: 11px;
  border-radius: 22px;
  background: linear-gradient(180deg, #2b292e 0%, #1b1a1f 100%);
  border: 1px solid rgba(255, 255, 255, 0.11);
  box-shadow: 0 1px 0 rgba(255, 255, 255, 0.10) inset, 0 50px 120px -34px rgba(0, 0, 0, 0.92);
}
.bezel-frame img {
  width: 100%;
  border-radius: 14px;
  background: #1d1c20;
  border: 1px solid rgba(255, 255, 255, 0.06);
}

/* Key-Value Mapping Rows (Mos Section 03 <dl> craft) */
.spec-dl {
  margin: 22px 0 0;
  border-top: 1px solid rgba(255, 255, 255, 0.09);
  border-bottom: 1px solid rgba(255, 255, 255, 0.09);
  background: rgba(0, 0, 0, 0.78);
}
.spec-row {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 16px;
  padding: 11px 4px;
  border-bottom: 1px solid rgba(255, 255, 255, 0.07);
}
.spec-row:last-child { border-bottom: 0; }
.spec-row dt {
  font-family: var(--font-mono);
  font-size: 12px;
  color: var(--fg2);
}
.spec-row dd {
  margin: 0;
  font-family: var(--font-mono);
  font-size: 12.5px;
  color: rgba(255, 255, 255, 0.90);
  text-align: right;
}

.teal-pill {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  margin-top: 18px;
  padding: 5px 12px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.04);
  border: 1px solid rgba(255, 255, 255, 0.10);
  font-family: var(--font-mono);
  font-size: 11.5px;
  color: var(--fg1);
}
.teal-chip {
  padding: 2px 8px;
  border-radius: 999px;
  background: var(--teal);
  color: var(--teal-ink);
  font-weight: 700;
  font-size: 11px;
}

/* Editorial Cards / Guides / Comparison / FAQ */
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
  padding: 22px;
  border-radius: 18px;
  background: rgba(0, 0, 0, 0.78);
  border: 1px solid rgba(255, 255, 255, 0.09);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.04);
  transition: border-color 0.18s ease, background-color 0.18s ease;
}
.obs-card:hover {
  border-color: rgba(255, 255, 255, 0.18);
  background: rgba(14, 15, 19, 0.85);
}
.obs-card p { margin: 0; font-size: 14.5px; color: var(--fg1); line-height: 1.68; }
.obs-card p + p { margin-top: 10px; }
.obs-card strong { color: #ffffff; }

.card-link {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  margin-top: 14px;
  font-family: var(--font-mono);
  font-size: 12px;
  color: rgba(255, 255, 255, 0.84);
}
.card-link:hover { color: #ffffff; }

/* Facts Strip */
.facts-strip {
  display: grid;
  grid-template-columns: repeat(6, minmax(0, 1fr));
  gap: 1px;
  margin-top: 34px;
  border-radius: 16px;
  overflow: hidden;
  border: 1px solid rgba(255, 255, 255, 0.09);
  background: rgba(255, 255, 255, 0.08);
}
.fact-cell {
  background: rgba(6, 7, 10, 0.92);
  padding: 14px 16px;
}
.fact-cell dt {
  font-family: var(--font-mono);
  font-size: 10px;
  letter-spacing: 0.14em;
  text-transform: uppercase;
  color: var(--fg2);
  margin-bottom: 4px;
}
.fact-cell dd {
  margin: 0;
  font-family: var(--font-mono);
  font-size: 12.5px;
  font-weight: 500;
  color: rgba(255, 255, 255, 0.92);
}

/* Monochrome Obsidian Tables */
.table-wrap {
  overflow-x: auto;
  border-radius: 18px;
  background: rgba(0, 0, 0, 0.82);
  border: 1px solid rgba(255, 255, 255, 0.09);
}
table {
  width: 100%;
  border-collapse: collapse;
  font-size: 14px;
}
th, td {
  padding: 12px 13px;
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
tbody tr.highlight-row { background: rgba(255, 255, 255, 0.055); }
tbody tr.highlight-row td { color: rgba(255, 255, 255, 0.94); }
tbody tr.highlight-row td:first-child { font-weight: 700; color: #ffffff; }

/* FAQ Editorial List (100% visible for RAG & instant scanning) */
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

/* Code Blocks & Steps */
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
  background: #090a0e;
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
  margin: 10px 0 0;
}

.check-list {
  list-style: none;
  padding: 0;
  margin: 16px 0 0;
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 12px 24px;
}
.check-list li {
  position: relative;
  padding-left: 22px;
  font-size: 14.5px;
  color: var(--fg1);
}
.check-list li::before {
  content: "✓";
  position: absolute;
  left: 0;
  color: var(--teal);
  font-family: var(--font-mono);
  font-weight: 700;
}

/* Companion Banner & Release List */
.companion-panel {
  display: grid;
  grid-template-columns: 1.15fr 0.85fr;
  gap: 28px;
  align-items: center;
  padding: 28px;
  border-radius: 22px;
  background: rgba(0, 0, 0, 0.80);
  border: 1px solid rgba(255, 255, 255, 0.10);
}
.edge-diagram {
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  min-height: 228px;
  padding: 14px;
  border-radius: 18px;
  background:
    radial-gradient(70% 50% at 50% 0%, rgba(46, 200, 176, 0.14), transparent 70%),
    radial-gradient(70% 50% at 50% 100%, rgba(255, 255, 255, 0.08), transparent 70%),
    #0a0b0f;
  border: 1px solid rgba(255, 255, 255, 0.12);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.06);
}
.edge-strip {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 8px 12px;
  border-radius: 10px;
  font-family: var(--font-mono);
  font-size: 11px;
}
.edge-top {
  background: rgba(46, 200, 176, 0.14);
  border: 1px solid rgba(46, 200, 176, 0.42);
  color: #ffffff;
}
.edge-bottom {
  background: rgba(255, 255, 255, 0.08);
  border: 1px solid rgba(255, 255, 255, 0.24);
  color: #ffffff;
}
.edge-center {
  text-align: center;
  padding: 22px 12px;
  font-family: var(--font-mono);
  font-size: 11px;
  letter-spacing: 0.18em;
  text-transform: uppercase;
  color: var(--fg2);
}

.release-list { display: grid; gap: 16px; }
.release-item {
  padding: 22px 24px;
  border-radius: 18px;
  background: rgba(0, 0, 0, 0.80);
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

/* Closing CTA (Mos final bold statement) */
.closing-cta {
  padding: 68px 0 84px;
}
.closing-cta h2 {
  font-size: clamp(2.2rem, 5.2vw, 62px);
  line-height: 0.98;
  letter-spacing: -0.025em;
  max-width: 780px;
}

/* Breadcrumb */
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

/* Footer (Mos minimalist monospace bar) */
.site-footer {
  border-top: 1px solid rgba(255, 255, 255, 0.08);
  padding: 32px 0 92px;
  font-family: var(--font-mono);
  font-size: 11.5px;
  color: var(--fg2);
}
.footer-grid {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 16px 28px;
}
.footer-links {
  display: flex;
  flex-wrap: wrap;
  gap: 10px 16px;
}
.footer-links a { color: var(--fg2); }
.footer-links a:hover { color: #ffffff; }

/* Homebrew Modal (Mos dark glass dialog) */
.modal-backdrop {
  position: fixed;
  inset: 0;
  z-index: 120;
  display: none;
  align-items: center;
  justify-content: center;
  padding: 20px;
  background: rgba(0, 0, 0, 0.72);
  backdrop-filter: blur(14px);
}
.modal-backdrop.is-open { display: flex; }
.modal-card {
  width: 100%;
  max-width: 680px;
  border-radius: 22px;
  padding: 24px 26px;
  background: #0b0c10;
  border: 1px solid rgba(255, 255, 255, 0.14);
  box-shadow: 0 40px 120px rgba(0, 0, 0, 0.92), inset 0 1px 0 rgba(255, 255, 255, 0.08);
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

@media (max-width: 900px) {
  .sim-grid, .card-grid-3, .card-grid-2, .check-list, .companion-panel {
    grid-template-columns: 1fr;
  }
  .split-grid { grid-template-columns: 1fr; gap: 26px; }
  .col-media, .col-copy { grid-column: auto; }
  .split-flip .col-copy { order: 2; }
  .split-flip .col-media { order: 1; }
  .facts-strip { grid-template-columns: repeat(2, minmax(0, 1fr)); }
}

@media (max-width: 640px) {
  .container { padding: 0 16px; }
  .site-header { padding: 10px 10px 0; }
  .nav-shell { padding: 8px 12px; }
  .brand { font-size: 18px; }
  .nav-pill { height: 34px; padding: 0 10px; font-size: 11px; }
  .hero { padding: 112px 0 48px; min-height: auto; }
  .btn { height: 46px; padding: 0 18px; font-size: 14px; }
  .closing-cta { padding: 48px 0 56px; }
}

@media (prefers-reduced-motion: reduce) {
  .hero-brush path { animation: none; stroke-dashoffset: 0; }
  #flow-canvas { display: none; }
}
"""

INTERACTIVE_JS = """\
<script>
(function () {
  /* 1. Ambient monochrome flow-field canvas (Mos subtle swirling motion) */
  var canvas = document.getElementById('flow-canvas');
  var reduceMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (canvas && !reduceMotion) {
    var ctx = canvas.getContext('2d');
    var w = 0, h = 0, dpr = Math.min(window.devicePixelRatio || 1, 2);
    var particles = [];
    function resize() {
      w = window.innerWidth;
      h = window.innerHeight;
      canvas.width = Math.floor(w * dpr);
      canvas.height = Math.floor(h * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      var target = Math.min(95, Math.max(42, Math.floor((w * h) / 19000)));
      particles = [];
      for (var i = 0; i < target; i++) {
        particles.push({
          x: Math.random() * w,
          y: Math.random() * h,
          len: 14 + Math.random() * 26,
          speed: 0.24 + Math.random() * 0.42,
          alpha: 0.06 + Math.random() * 0.14
        });
      }
    }
    resize();
    window.addEventListener('resize', resize, { passive: true });
    var t = 0;
    function tick() {
      ctx.clearRect(0, 0, w, h);
      t += 0.0022;
      var cx = w * 0.42, cy = h * 0.46;
      for (var i = 0; i < particles.length; i++) {
        var p = particles[i];
        var dx = p.x - cx, dy = p.y - cy;
        var angle = Math.atan2(dy, dx) + 1.48 + Math.sin(dx * 0.0025 + t) * 0.35;
        var vx = Math.cos(angle) * p.speed;
        var vy = Math.sin(angle) * p.speed;
        ctx.strokeStyle = 'rgba(255,255,255,' + p.alpha.toFixed(3) + ')';
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.moveTo(p.x, p.y);
        ctx.lineTo(p.x - Math.cos(angle) * p.len, p.y - Math.sin(angle) * p.len);
        ctx.stroke();
        p.x += vx;
        p.y += vy;
        if (p.x < -40 || p.x > w + 40 || p.y < -40 || p.y > h + 40) {
          p.x = Math.random() * w;
          p.y = Math.random() * h;
        }
      }
      requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);
  }

  /* 2. Copy buttons & Homebrew Modal */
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

  /* 3. Interactive DockFlip Simulator */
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
      } else if (mode === 'min') {
        dfW1.classList.add('is-minimized');
        dfW2.classList.add('is-minimized');
      } else {
        dfW1.classList.add('is-minimized');
        dfW2.classList.add('is-minimized');
      }
      if (dfLog) dfLog.textContent = dfBtn.getAttribute('data-done-' + mode) || 'Toggled';
    }

    if (dfBtn) {
      dfBtn.addEventListener('click', function () {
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

  /* 4. Interactive TopSwitch Simulator */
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
<html lang="{esc(loc['lang'])}">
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
  <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=IBM+Plex+Mono:wght@400;500&family=Space+Grotesk:wght@400;500;600;700&family=Syne:wght@600;700&display=swap">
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
    changelog_href = f"{prefix}changelog/" if lang == "en" else f"{prefix}zh/changelog/"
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
      <img src="{prefix}assets/app-icon.png" width="34" height="34" alt="{esc(cfg['app_name'])} icon">
      <span>{esc(cfg['app_name'])}</span>
    </a>
    <nav class="site-nav" aria-label="{esc(nav['aria_label'])}">
      <a class="nav-pill" href="{compare_href}"{current('compare')}>✦ {esc(nav['compare'])}</a>
      <a class="nav-pill" href="{faq_href}"{current('faq')}>{esc(nav['faq'])}</a>
      <a class="nav-pill" href="{changelog_href}"{current('changelog')}>{esc(nav['changelog'])}</a>
      <a class="nav-pill" href="{switch_href}" hreflang="{switch_lang}" title="Switch language">{switch_label}</a>
      <a class="nav-pill nav-icon-btn" href="{esc(repo_url)}" aria-label="GitHub">{GITHUB_SVG}</a>
    </nav>
  </div>
</header>"""


def render_brew_modal(cfg: dict[str, Any], meta: dict[str, str], lang: str) -> str:
    loc = cfg["locales"][lang]
    brew_cmd = "\n".join(cfg["brew_commands"])
    title = loc["install_brew_title"]
    note = loc["install_brew_note"]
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
    <p style="margin:0; color:var(--fg2); font-size:13px;">{render_inline(note)}</p>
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
        left_title = "未使用 DockFlip" if is_zh else "Without DockFlip"
        left_badge = "原生行为" if is_zh else "native macOS"
        left_hint = "点一下高亮的应用图标试试" if is_zh else "Click the active white Dock icon"
        left_noop = "无任何响应（macOS 默认行为）" if is_zh else "Nothing happens (macOS default)"
        right_title = "开启 DockFlip" if is_zh else "With DockFlip"
        right_badge = "实时收放" if is_zh else "instant toggle"
        r_hide = "已隐藏全部窗口（无缩略图）" if is_zh else "All windows hidden · 0 thumbnails"
        r_min = "已最小化当前桌面窗口" if is_zh else "Minimized current Space windows"
        r_smart = "智能收起 2 窗 · 保留手动最小化窗" if is_zh else "Minimized 2 · kept manual window untouched"
        rd_hide = "点击高亮图标：隐藏或还原" if is_zh else "Click active icon: hide or restore"
        rd_min = "点击高亮图标：最小化全部" if is_zh else "Click active icon: minimize all"
        rd_smart = "点击高亮图标：仅收放可见组" if is_zh else "Click active icon: toggle visible group"
        m_hide = "隐藏应用" if is_zh else "Hide App"
        m_min = "最小化" if is_zh else "Minimize"
        m_smart = "智能收起" if is_zh else "Smart Minimize"
        w_manual_lbl = "已手动最小化（不动）" if is_zh else "Manually minimized (untouched)"
        return f"""\
      <div class="sim-grid" id="sim-dock">
        <div class="sim-card">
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
              <span class="dock-btn" aria-hidden="true">F</span>
              <button class="dock-btn active-app" id="sim-dock-native-btn" type="button" data-noop="{esc(left_noop)}" title="{esc(left_hint)}">P</button>
              <span class="dock-btn" aria-hidden="true">M</span>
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
                  <div class="win-tag">{esc(w_manual_lbl)}</div>
                </div>
              </div>
            </div>
            <div class="mini-dock">
              <span class="dock-btn" aria-hidden="true">F</span>
              <button class="dock-btn active-app" id="sim-dock-df-btn" type="button"
                data-ready-hide="{esc(rd_hide)}" data-done-hide="{esc(r_hide)}"
                data-ready-min="{esc(rd_min)}" data-done-min="{esc(r_min)}"
                data-ready-smart="{esc(rd_smart)}" data-done-smart="{esc(r_smart)}">P</button>
              <span class="dock-btn" aria-hidden="true">M</span>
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
    left_title = "窗口内起滑（防误切保护）" if is_zh else "Inside a Window (Scroll Guard)"
    left_badge = "保持滚动原窗口" if is_zh else "guarded"
    left_hint = "在下方列表滚动：指针飘上顶栏也不误切" if is_zh else "Scroll below: drifting upward never misfires"
    right_title = "移至顶部菜单栏任意位置滚动" if is_zh else "Scroll Anywhere on the Top Menu Bar"
    right_badge = "实时切换" if is_zh else "live switch"
    bar_prompt = "在此菜单栏直接滚动滚轮 / 双指滑动" if is_zh else "Scroll wheel or swipe right here"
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
        <div class="sim-card">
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
                <div class="space-slide"><div class="space-card"><div class="win-lights"><span></span><span></span><span></span></div><div class="win-tag">Desktop 1 · Mail &amp; Calendar</div><div class="win-bar-sk short"></div></div></div>
                <div class="space-slide"><div class="space-card"><div class="win-lights"><span></span><span></span><span></span></div><div class="win-tag">Desktop 2 · Code &amp; Terminal</div><div class="win-bar-sk"></div></div></div>
                <div class="space-slide"><div class="space-card"><div class="win-lights"><span></span><span></span><span></span></div><div class="win-tag">Desktop 3 · Docs &amp; Design</div><div class="win-bar-sk short"></div></div></div>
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
                <button class="mode-pill" type="button" data-sim-step="-1">←</button>
                <button class="mode-pill" type="button" data-sim-step="1">→</button>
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
        f'        <div class="fact-cell"><dt>{esc(f["label"])}</dt><dd>{esc(f["value"])}</dd></div>'
        for f in loc["facts"]
    )
    s02_rows = "\n".join(
        f'          <div class="spec-row"><dt>{esc(r["k"])}</dt><dd>{render_inline(r["v"])}</dd></div>'
        for r in mos["s02_rows"]
    )
    s03_rows = "\n".join(
        f'          <div class="spec-row"><dt>{esc(r["k"])}</dt><dd>{render_inline(r["v"])}</dd></div>'
        for r in mos["s03_rows"]
    )
    guides_html = "\n".join(
        f"""\
        <article class="obs-card">
          <h3><a href="{prefix}{('guides/' if lang == 'en' else 'zh/guides/') + esc(g['slug'])}/">{esc(g['h1'])}</a></h3>
          <p>{render_inline(g['card_summary'])}</p>
          <a class="card-link" href="{prefix}{('guides/' if lang == 'en' else 'zh/guides/') + esc(g['slug'])}/">{esc(loc['read_guide'])} →</a>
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
      <h1 class="hero-title">
        {esc(mos['hero_line1'])}<br>
        {esc(mos['hero_line2_pre'])}<span class="underline-wrap">{esc(mos['hero_line2_accent'])}{brush_svg}</span>{esc(mos['hero_line2_post'])}
      </h1>
      <p class="hero-lead">{render_inline(loc['answer_lead'])}</p>
      <div class="cta-row">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{DOWNLOAD_SVG}<span>{esc(mos['cta_primary'])}</span></a>
        <button class="btn btn-secondary" type="button" data-open-brew>{TERMINAL_SVG}<span>{esc(loc['cta_brew'])}</span></button>
        <a class="btn btn-secondary" href="{esc(repo_url)}">{GITHUB_SVG}<span>GitHub</span></a>
      </div>
      <p class="hero-meta">{esc(mos['hero_meta'])}</p>
      <a class="scroll-cue" href="#feel">{esc(mos['scroll_cue'])}</a>
    </div>
  </section>

  {render_divider(mos['divider_01'])}

  <section class="section" id="feel" aria-labelledby="s01-heading">
    <div class="container">
      {render_eyebrow('01', mos['s01_eyebrow'])}
      <h2 id="s01-heading">{esc(mos['s01_title'])}</h2>
      <p class="section-lead">{render_inline(mos['s01_body'])}</p>
{render_simulator(cfg, lang)}
      <dl class="facts-strip" aria-label="{esc(loc['facts_aria'])}">
{facts_html}
      </dl>
    </div>
  </section>

  {render_divider()}

  <section class="section" aria-labelledby="s02-heading">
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

  <section class="section" aria-labelledby="s03-heading">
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

  <section class="section" id="comparison" aria-labelledby="s04-heading">
    <div class="container">
      {render_eyebrow('04', mos['s04_eyebrow'])}
      <h2 class="split-h2" id="s04-heading">{esc(loc['compare_preview']['title'])}</h2>
      <p class="section-lead">{render_inline(loc['compare_preview']['lead'])}</p>
      <div class="table-wrap">
        <table>
          <thead><tr>{cmp_headers}</tr></thead>
          <tbody>
{cmp_rows}
          </tbody>
        </table>
      </div>
      <a class="card-link" style="margin-top:18px;" href="{compare_href}">{esc(loc['compare_preview']['more_link'])} →</a>
    </div>
  </section>

  {render_divider()}

  <section class="section" aria-labelledby="guides-heading">
    <div class="container">
      {render_eyebrow('05', mos['s05_eyebrow'])}
      <h2 class="split-h2" id="guides-heading">{esc(loc['guides_section_title'])}</h2>
      <p class="section-lead">{render_inline(loc['guides_section_lead'])}</p>
      <div class="card-grid-2">
{guides_html}
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section" id="install" aria-labelledby="privacy-heading">
    <div class="container">
      <div class="card-grid-2">
        <article class="obs-card">
          {render_eyebrow('06', mos['s06_install_eyebrow'])}
          <h3 id="install-heading" style="font-size:1.45rem; margin-bottom:10px;">{esc(loc['howto_title'])}</h3>
          <ol class="steps-list">
{steps_html}
          </ol>
          <p class="sha-line">SHA-256 ({esc(meta['dmg_name'])}): {esc(meta['sha256'])}</p>
        </article>
        <article class="obs-card">
          {render_eyebrow('07', mos['s07_privacy_eyebrow'])}
          <h3 id="privacy-heading" style="font-size:1.45rem; margin-bottom:10px;">{esc(loc['privacy_title'])}</h3>
          <p>{render_inline(loc['privacy_lead'])}</p>
          <ul class="check-list" style="grid-template-columns:1fr; gap:10px;">
{privacy_html}
          </ul>
        </article>
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="section" aria-labelledby="faq-heading">
    <div class="container">
      {render_eyebrow('08', 'FAQ')}
      <h2 class="split-h2" id="faq-heading">{esc(loc['faq_section_title'])}</h2>
      <p class="section-lead">{render_inline(loc['faq_section_lead'])}</p>
      <div class="faq-list">
{faqs_html}
      </div>
      <a class="card-link" style="margin-top:18px;" href="{faq_href}">{esc(loc['faq_more_link'])} →</a>
    </div>
  </section>

  {render_divider()}

  <section class="section" aria-labelledby="companion-heading">
    <div class="container">
      <div class="companion-panel">
        <div>
          {render_eyebrow('09', mos['s09_eyebrow'])}
          <h2 class="split-h2" id="companion-heading" style="font-size:clamp(1.6rem,3vw,34px);">{esc(loc['companion_title'])}</h2>
          <p class="section-lead" style="margin-bottom:20px;">{render_inline(loc['companion_body'])}</p>
          <div class="cta-row" style="margin-top:0;">
            <a class="btn btn-primary" href="{esc(comp_url)}">{esc(loc['companion_cta'])}</a>
            <a class="btn btn-secondary" href="{esc(companion['repo_url'])}">{GITHUB_SVG}<span>{esc(companion['name'])}</span></a>
          </div>
        </div>
        <a href="{esc(comp_url)}" aria-label="{esc(loc['companion_alt'])}">
          <div class="edge-diagram">
            <div class="edge-strip edge-top">
              <span>TopSwitch · {'顶部菜单栏' if lang == 'zh' else 'Top Menu Bar'}</span>
              <span>{'滚动切桌面 / ⌘Tab' if lang == 'zh' else 'Scroll Spaces & ⌘Tab'}</span>
            </div>
            <div class="edge-center">macOS Screen-Edge Suite<br><span style="opacity:0.65;">100% Offline · MIT</span></div>
            <div class="edge-strip edge-bottom">
              <span>DockFlip · {'底部程序坞' if lang == 'zh' else 'Bottom Dock'}</span>
              <span>{'点击收放 / 预览关窗' if lang == 'zh' else 'Click Toggle & Close'}</span>
            </div>
          </div>
        </a>
      </div>
    </div>
  </section>

  {render_divider()}

  <section class="closing-cta">
    <div class="container">
      <h2>{esc(mos['closing_line1'])}<br>{esc(mos['closing_line2'])}</h2>
      <div class="cta-row">
        <a class="btn btn-primary" href="{esc(meta['dmg_url'])}">{DOWNLOAD_SVG}<span>{esc(mos['cta_primary'])}</span></a>
        <button class="btn btn-secondary" type="button" data-open-brew>{TERMINAL_SVG}<span>{esc(loc['cta_brew'])}</span></button>
        <a class="btn btn-secondary" href="{changelog_href}">{esc(loc['all_releases'])}</a>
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
