#!/usr/bin/env bash
# 一键打包并发布 OneLedger Android 更新包到本地 releases/ 目录（可选同步至远端服务器）。
#
# 用法示例：
#   ./scripts/publish_mobile_release.sh \
#     --api-url https://zreomacbook-pro.tail2db290.ts.net:8443/api/v1 \
#     --changelog "修复已知问题并优化加载速度"
#
# 默认仅打包 android-arm64（体积约 25 MiB，兼容绝大多数近 8 年真机）；
# 如需同时包含 armeabi-v7a / x86_64 全架构胖包，追加 --universal。
#
# 部署到云服务器后，追加 --ssh 即可自动同步：
#   ./scripts/publish_mobile_release.sh \
#     --api-url https://ledger.example.com/api/v1 \
#     --changelog "新增功能" \
#     --ssh user@server:/opt/OneLedger/releases

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MOBILE_DIR="$ROOT_DIR/mobile"
PUBSPEC="$MOBILE_DIR/pubspec.yaml"
RELEASES_DIR="$ROOT_DIR/releases"

API_URL=""
CHANGELOG="常规功能优化与问题修复"
OVERRIDE_VERSION=""
NO_BUMP=0
FORCE_UPDATE=0
UNIVERSAL=0
SSH_TARGET=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --api-url)
      API_URL="${2:-}"
      shift 2
      ;;
    --changelog)
      CHANGELOG="${2:-}"
      shift 2
      ;;
    --version)
      OVERRIDE_VERSION="${2:-}"
      shift 2
      ;;
    --no-bump)
      NO_BUMP=1
      shift
      ;;
    --force)
      FORCE_UPDATE=1
      shift
      ;;
    --universal)
      UNIVERSAL=1
      shift
      ;;
    --ssh)
      SSH_TARGET="${2:-}"
      shift 2
      ;;
    -h|--help)
      sed -n '2,18p' "$0"
      exit 0
      ;;
    *)
      echo "未知参数: $1" >&2
      exit 1
      ;;
  esac
done

if [[ -z "$API_URL" ]]; then
  echo "错误: 必须通过 --api-url 指定后端地址（例如 https://your-domain/api/v1）" >&2
  exit 1
fi

if [[ "$API_URL" != */api/v1 ]]; then
  echo "错误: --api-url 必须以 /api/v1 结尾，当前为: $API_URL" >&2
  exit 1
fi

# 读取并按需递增 pubspec.yaml 中的 version: X.Y.Z+BUILD。
VERSION_PAIR="$(python3 - "$PUBSPEC" "$OVERRIDE_VERSION" "$NO_BUMP" <<'PY'
import re, sys
from pathlib import Path

pubspec_path = Path(sys.argv[1])
override_name = sys.argv[2].strip()
no_bump = sys.argv[3] == "1"

content = pubspec_path.read_text(encoding="utf-8")
m = re.search(r"(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$", content)
if not m:
    raise SystemExit("无法在 pubspec.yaml 中解析 version: X.Y.Z+BUILD")

name, code_str = m.group(1), m.group(2)
new_name = override_name if override_name else name
new_code = int(code_str) if no_bump else int(code_str) + 1

if new_name != name or new_code != int(code_str):
    updated = content[:m.start()] + f"version: {new_name}+{new_code}" + content[m.end():]
    pubspec_path.write_text(updated, encoding="utf-8")

print(f"{new_name} {new_code}")
PY
)"

VERSION_NAME="$(echo "$VERSION_PAIR" | awk '{print $1}')"
VERSION_CODE="$(echo "$VERSION_PAIR" | awk '{print $2}')"
APK_FILE_NAME="oneledger-android-${VERSION_NAME}+${VERSION_CODE}.apk"

echo "=> 准备构建 OneLedger Android v${VERSION_NAME} (${VERSION_CODE})"
echo "=> 后端地址: ${API_URL}"

cd "$MOBILE_DIR"
if [[ "$UNIVERSAL" -eq 1 ]]; then
  ARCH_LABEL="universal"
  echo "=> 目标架构: 全架构通用包（arm64-v8a / armeabi-v7a / x86_64）"
  flutter build apk --release --dart-define="API_BASE_URL=${API_URL}"
else
  ARCH_LABEL="arm64-v8a"
  echo "=> 目标架构: arm64-v8a 精简包（体积减少约 64%）"
  flutter build apk --release --target-platform android-arm64 --dart-define="API_BASE_URL=${API_URL}"
fi

BUILT_APK="$MOBILE_DIR/build/app/outputs/flutter-apk/app-release.apk"
if [[ ! -f "$BUILT_APK" ]]; then
  echo "错误: 未找到构建产物 $BUILT_APK" >&2
  exit 1
fi

mkdir -p "$RELEASES_DIR"
DEST_APK="$RELEASES_DIR/$APK_FILE_NAME"
cp "$BUILT_APK" "$DEST_APK"

# 计算跨平台 SHA-256 摘要（macOS 使用 shasum，Linux 回退 sha256sum）。
if command -v shasum >/dev/null 2>&1; then
  SHA256="$(shasum -a 256 "$DEST_APK" | awk '{print $1}')"
else
  SHA256="$(sha256sum "$DEST_APK" | awk '{print $1}')"
fi

# 原子写入 latest.json（先写临时文件再 rename，避免客户端读到半截 JSON）。
python3 - "$RELEASES_DIR" "$VERSION_NAME" "$VERSION_CODE" "$APK_FILE_NAME" "$SHA256" "$CHANGELOG" "$FORCE_UPDATE" <<'PY'
import json, os, sys
from datetime import datetime, timezone
from pathlib import Path

releases_dir = Path(sys.argv[1])
version_name = sys.argv[2]
version_code = int(sys.argv[3])
file_name = sys.argv[4]
sha256 = sys.argv[5].lower()
changelog = sys.argv[6]
force_update = sys.argv[7] == "1"

apk_path = releases_dir / file_name
payload = {
    "platform": "android",
    "version_name": version_name,
    "version_code": version_code,
    "file_name": file_name,
    "file_size": apk_path.stat().st_size,
    "sha256": sha256,
    "changelog": changelog,
    "force_update": force_update,
    "published_at": datetime.now(timezone.utc).isoformat().replace("+00:00", "Z"),
    "download_path": "/app/releases/download",
}

tmp_path = releases_dir / "latest.json.tmp"
target_path = releases_dir / "latest.json"
tmp_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
os.replace(tmp_path, target_path)
PY

# 仅保留最近 2 个 APK 文件，避免磁盘堆积。
python3 - "$RELEASES_DIR" <<'PY'
import sys
from pathlib import Path

releases_dir = Path(sys.argv[1])
apks = sorted(
    [p for p in releases_dir.iterdir() if p.is_file() and p.suffix.lower() == ".apk"],
    key=lambda p: p.stat().st_mtime,
    reverse=True,
)
for stale in apks[2:]:
    stale.unlink(missing_ok=True)
PY

APK_SIZE_MIB="$(python3 - "$DEST_APK" <<'PY'
import sys
from pathlib import Path
print(f"{Path(sys.argv[1]).stat().st_size / (1024 * 1024):.2f} MiB")
PY
)"
echo "=> 已发布至本地: $DEST_APK (${ARCH_LABEL}, ${APK_SIZE_MIB})"
echo "=> SHA-256: $SHA256"

if [[ -n "$SSH_TARGET" ]]; then
  SSH_HOST="${SSH_TARGET%%:*}"
  SSH_PATH="${SSH_TARGET#*:}"
  if [[ "$SSH_HOST" == "$SSH_PATH" || -z "$SSH_PATH" ]]; then
    echo "错误: --ssh 格式应为 user@host:/path/to/OneLedger/releases" >&2
    exit 1
  fi
  echo "=> 正在同步至远端服务器: ${SSH_TARGET}"
  ssh "$SSH_HOST" "mkdir -p '$SSH_PATH'"
  scp "$DEST_APK" "${SSH_HOST}:${SSH_PATH}/${APK_FILE_NAME}"
  scp "$RELEASES_DIR/latest.json" "${SSH_HOST}:${SSH_PATH}/latest.json"
  echo "=> 远端同步完成"
fi
