#!/usr/bin/env bash
set -euo pipefail

# 静态热路径架构边界与零泄露检查（参考 Mos lint-scroll-boundary.sh）
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

python3 - "$ROOT_DIR" <<'PY'
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
violations = []

PURE_HOT_FILES = {
    "Sources/TopSwitchCore/MenuBarGeometry.swift",
    "Sources/TopSwitchCore/ScrollGestureRecognizer.swift",
    "Sources/TopSwitchCore/ScrollFrame.swift",
}
HOT_SERVICE_FILES = {
    "Sources/TopSwitchCore/EventTapService.swift",
}
CORE_DIR = root / "Sources/TopSwitchCore"
APP_DIR = root / "Sources/TopSwitch"

GLOBAL_FORBIDDEN = [
    (re.compile(r"\bDispatchQueue\.main\.sync\b"), "DispatchQueue.main.sync risks deadlock with EventTap thread"),
    (re.compile(r"\bThread\.sleep\s*\(|(?<![A-Za-z0-9_.])(?:usleep|sleep)\s*\("), "Blocking sleep call is forbidden in TopSwitchCore"),
]

HOT_FORBIDDEN = [
    (re.compile(r"\bNSLog\s*\("), "NSLog() is forbidden in hot path outside #if DEBUG"),
    (re.compile(r"(?<![A-Za-z0-9_])print\s*\("), "print() is forbidden in hot path outside #if DEBUG"),
    (re.compile(r"\bUserDefaults\.standard\b"), "Direct UserDefaults.standard access is forbidden in hot path"),
]

PURE_HOT_EXTRA = [
    (re.compile(r"\bCGWindowListCopyWindowInfo\b"), "CGWindowListCopyWindowInfo IPC is forbidden in pure hot-path file"),
    (re.compile(r"\bNSLock\b"), "Use os_unfair_lock_s instead of NSLock in pure hot-path file"),
]

DEBUG_ONLY_FLAGS = (
    "--preview-welcome",
    "--slow-motion",
)

def strip_comment(line: str) -> str:
    idx = line.find("//")
    return line[:idx] if idx != -1 else line

def parse_if_stack(stack, stripped):
    if stripped.startswith("#if "):
        cond = stripped[4:].strip()
        is_debug = ("||" not in cond) and bool(re.search(r"(?<![!A-Za-z0-9_])DEBUG\b", cond))
        stack.append(is_debug)
        return True
    if stripped.startswith("#elseif "):
        if stack:
            cond = stripped[8:].strip()
            stack[-1] = ("||" not in cond) and bool(re.search(r"(?<![!A-Za-z0-9_])DEBUG\b", cond))
        return True
    if stripped.startswith("#else"):
        if stack:
            stack[-1] = False
        return True
    if stripped.startswith("#endif"):
        if stack:
            stack.pop()
        return True
    return False

for path in sorted(CORE_DIR.rglob("*.swift")):
    rel = str(path.relative_to(root))
    stack = []
    for lineno, raw in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
        stripped = raw.strip()
        if parse_if_stack(stack, stripped):
            continue
        in_debug = any(stack)
        if in_debug:
            continue
        code = strip_comment(raw)
        if rel in PURE_HOT_FILES or rel in HOT_SERVICE_FILES:
            for rx, msg in GLOBAL_FORBIDDEN + HOT_FORBIDDEN:
                if rx.search(code):
                    violations.append(f"[HOT-PATH] {rel}:{lineno}: {msg}")
        if rel in PURE_HOT_FILES:
            for rx, msg in PURE_HOT_EXTRA:
                if rx.search(code):
                    violations.append(f"[PURE-HOT] {rel}:{lineno}: {msg}")

for path in sorted(APP_DIR.rglob("*.swift")):
    rel = str(path.relative_to(root))
    stack = []
    for lineno, raw in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
        stripped = raw.strip()
        if parse_if_stack(stack, stripped):
            continue
        in_debug = any(stack)
        code = strip_comment(raw)
        for flag in DEBUG_ONLY_FLAGS:
            if flag in code and not in_debug:
                violations.append(f"[ZERO-LEAK] {rel}:{lineno}: debug flag '{flag}' used outside #if DEBUG")

if violations:
    for v in violations:
        print(f"FAIL: {v}")
    print(f"TopSwitch hot-path lint FAILED with {len(violations)} violation(s).")
    sys.exit(1)

print("PASS: TopSwitch hot-path boundary and zero-leak checks passed.")
PY
