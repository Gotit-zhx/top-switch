#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "用法：$0 <version> <sha256>" >&2
    echo "示例：$0 1.0.0 e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" >&2
    exit 1
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
CASK_FILE="$ROOT_DIR/Casks/topswitch.rb"
VERSION="${1#v}"
SHA256="$2"

if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "错误：无效的语义化版本号：$1" >&2
    exit 1
fi

if [[ ! "$SHA256" =~ ^[0-9a-fA-F]{64}$ && "$SHA256" != ":no_check" ]]; then
    echo "错误：无效的 SHA-256 校验值：$SHA256" >&2
    exit 1
fi

SHA_LINE="  sha256 \"${SHA256}\""
if [[ "$SHA256" == ":no_check" ]]; then
    SHA_LINE="  sha256 :no_check"
fi

python3 - "$CASK_FILE" "$VERSION" "$SHA_LINE" <<'PY'
import pathlib, re, sys

cask_path = pathlib.Path(sys.argv[1])
version = sys.argv[2]
sha_line = sys.argv[3]

text = cask_path.read_text(encoding="utf-8")
text, v_count = re.subn(
    r'^  version ".*"$',
    lambda _: f'  version "{version}"',
    text,
    count=1,
    flags=re.MULTILINE,
)
text, s_count = re.subn(
    r'^  sha256 .*$',
    lambda _: sha_line,
    text,
    count=1,
    flags=re.MULTILINE,
)

if v_count != 1 or s_count != 1:
    raise SystemExit(f"Failed to update Cask fields (version={v_count}, sha256={s_count})")

cask_path.write_text(text, encoding="utf-8")
PY

echo "✅ 已更新 $CASK_FILE -> version \"$VERSION\", $SHA_LINE"
