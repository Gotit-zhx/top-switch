#!/usr/bin/env bash
set -euo pipefail

# 静态热路径架构边界、锁安全与零调试泄露检查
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
    "Sources/TopSwitchCore/TapRuntimeContext.swift",
}
CORE_DIR = root / "Sources/TopSwitchCore"
PROD_DIRS = [
    root / "Sources/TopSwitchCore",
    root / "Sources/TopSwitchApp",
    root / "Sources/TopSwitch",
]
APP_UI_DIRS = [
    root / "Sources/TopSwitchApp",
    root / "Sources/TopSwitch",
]

GLOBAL_FORBIDDEN = [
    (re.compile(r"\bDispatchQueue\.main\.sync\b"), "DispatchQueue.main.sync risks deadlock with EventTap thread"),
    (
        re.compile(r"\bThread\.sleep\s*\(|(?<![A-Za-z0-9_.])(?:usleep|sleep)\s*\("),
        "Blocking sleep call is forbidden in TopSwitchCore",
    ),
]

RAW_LOCK_FORBIDDEN = (
    re.compile(r"\bos_unfair_lock_s\s*\("),
    "Raw os_unfair_lock_s() is forbidden; use OSAllocatedUnfairLock instead",
)

HOT_FORBIDDEN = [
    (re.compile(r"\bNSLog\s*\("), "NSLog() is forbidden in hot path outside #if DEBUG"),
    (re.compile(r"(?<![A-Za-z0-9_.])print\s*\("), "print() is forbidden in hot path outside #if DEBUG"),
    (re.compile(r"\bUserDefaults\.standard\b"), "Direct UserDefaults.standard access is forbidden in hot path"),
]

PURE_HOT_EXTRA = [
    (re.compile(r"\bCGWindowListCopyWindowInfo\b"), "CGWindowListCopyWindowInfo IPC is forbidden in pure hot-path file"),
    (re.compile(r"\bNSLock\b"), "Use OSAllocatedUnfairLock instead of NSLock in pure hot-path file"),
]

DEBUG_ONLY_FLAGS = (
    "--preview-welcome",
    "--slow-motion",
)


def classify_if_condition(cond: str) -> tuple[str, bool]:
    """Return (kind, in_debug_only) for a Swift #if/#elseif condition."""
    c = cond.strip()
    if re.fullmatch(r"!\s*DEBUG", c):
        return ("not_debug", False)
    if "||" not in c and re.search(r"(?<![!A-Za-z0-9_])DEBUG\b", c):
        return ("debug_only", True)
    return ("other", False)


def update_if_stack(stack: list[tuple[str, bool]], stripped: str) -> bool:
    if stripped.startswith("#if ") or stripped == "#if":
        stack.append(classify_if_condition(stripped[3:]))
        return True
    if stripped.startswith("#elseif "):
        if stack:
            stack[-1] = classify_if_condition(stripped[8:])
        return True
    if stripped.startswith("#else"):
        if stack:
            kind, _ = stack[-1]
            if kind == "not_debug":
                stack[-1] = ("else_debug", True)
            else:
                stack[-1] = ("else_other", False)
        return True
    if stripped.startswith("#endif"):
        if stack:
            stack.pop()
        return True
    return False


def strip_comments_preserving_strings(text: str) -> list[tuple[int, str]]:
    """Strip // and nested /* ... */ comments while preserving string literals (e.g. 'https://...')."""
    lines_out: list[tuple[int, str]] = []
    block_depth = 0
    in_multiline_string = False

    for lineno, raw in enumerate(text.splitlines(), 1):
        out_chars: list[str] = []
        i = 0
        n = len(raw)
        in_string = False

        while i < n:
            if block_depth > 0:
                if raw[i : i + 2] == "/*":
                    block_depth += 1
                    i += 2
                elif raw[i : i + 2] == "*/":
                    block_depth -= 1
                    i += 2
                else:
                    i += 1
                continue

            if in_multiline_string:
                if raw[i : i + 3] == '"""':
                    out_chars.append('"""')
                    in_multiline_string = False
                    i += 3
                else:
                    out_chars.append(raw[i])
                    i += 1
                continue

            if in_string:
                ch = raw[i]
                out_chars.append(ch)
                if ch == "\\" and i + 1 < n:
                    out_chars.append(raw[i + 1])
                    i += 2
                    continue
                if ch == '"':
                    in_string = False
                i += 1
                continue

            # Outside comments and strings
            if raw[i : i + 2] == "//":
                break
            if raw[i : i + 2] == "/*":
                block_depth += 1
                i += 2
                continue
            if raw[i : i + 3] == '"""':
                out_chars.append('"""')
                in_multiline_string = True
                i += 3
                continue
            if raw[i] == '"':
                out_chars.append('"')
                in_string = True
                i += 1
                continue

            out_chars.append(raw[i])
            i += 1

        lines_out.append((lineno, "".join(out_chars)))

    return lines_out


def scan_file(path: Path):
    rel = str(path.relative_to(root))
    text = path.read_text(encoding="utf-8", errors="replace")
    stack: list[tuple[str, bool]] = []
    is_core = CORE_DIR in path.parents
    is_ui = any(d in path.parents for d in APP_UI_DIRS)

    for lineno, code in strip_comments_preserving_strings(text):
        stripped = code.strip()
        if update_if_stack(stack, stripped):
            continue
        in_debug = any(flag for _, flag in stack)

        # Raw os_unfair_lock_s() is forbidden in ALL production targets (even in DEBUG)
        rx_lock, msg_lock = RAW_LOCK_FORBIDDEN
        if rx_lock.search(code):
            violations.append(f"[LOCK-SAFETY] {rel}:{lineno}: {msg_lock}")

        if is_ui:
            for flag in DEBUG_ONLY_FLAGS:
                if flag in code and not in_debug:
                    violations.append(f"[ZERO-LEAK] {rel}:{lineno}: debug flag '{flag}' used outside #if DEBUG")

        if in_debug:
            continue

        if is_core:
            for rx, msg in GLOBAL_FORBIDDEN:
                if rx.search(code):
                    violations.append(f"[CORE-BOUNDARY] {rel}:{lineno}: {msg}")

        if rel in PURE_HOT_FILES or rel in HOT_SERVICE_FILES:
            for rx, msg in HOT_FORBIDDEN:
                if rx.search(code):
                    violations.append(f"[HOT-PATH] {rel}:{lineno}: {msg}")

        if rel in PURE_HOT_FILES:
            for rx, msg in PURE_HOT_EXTRA:
                if rx.search(code):
                    violations.append(f"[PURE-HOT] {rel}:{lineno}: {msg}")


for directory in PROD_DIRS:
    if directory.is_dir():
        for path in sorted(directory.rglob("*.swift")):
            scan_file(path)

if violations:
    for v in violations:
        print(f"FAIL: {v}")
    print(f"TopSwitch hot-path lint FAILED with {len(violations)} violation(s).")
    sys.exit(1)

print("PASS: TopSwitch hot-path boundary, lock safety, and zero-leak checks passed.")
PY
