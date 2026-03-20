#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="generate-manifest.sh"
source "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"

mode="release"
target="all"
version="${RELEASE_VERSION:-}"
artifacts_dir="$DEFAULT_RELEASE_DIR"
output=""
schema_dir="$DEFAULT_SCHEMA_DIR"
web_dir="$DEFAULT_WEB_DIR"
qmk_dir="$DEFAULT_QMK_DIR"
module_dir="$DEFAULT_MODULE_DIR"
timestamp=""
keyboard=""
keymap=""
release_tag=""
release_url=""

usage() {
  cat <<'EOF'
Usage: ./scripts/generate-manifest.sh [options]

Options:
  --mode <ci|release>
  --target <all|qmk>
  --version <value>
  --artifacts-dir <path>
  --output <path>
  --schema-dir <path>
  --web-dir <path>
  --qmk-dir <path>
  --module-dir <path>
  --timestamp <value>
  --keyboard <name>
  --keymap <name>
  --release-tag <value>
  --release-url <value>
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --mode)
      mode="$2"
      shift 2
      ;;
    --version)
      version="$2"
      shift 2
      ;;
    --target)
      target="$2"
      shift 2
      ;;
    --artifacts-dir)
      artifacts_dir="$2"
      shift 2
      ;;
    --output)
      output="$2"
      shift 2
      ;;
    --schema-dir)
      schema_dir="$2"
      shift 2
      ;;
    --web-dir)
      web_dir="$2"
      shift 2
      ;;
    --qmk-dir)
      qmk_dir="$2"
      shift 2
      ;;
    --module-dir)
      module_dir="$2"
      shift 2
      ;;
    --timestamp)
      timestamp="$2"
      shift 2
      ;;
    --keyboard)
      keyboard="$2"
      shift 2
      ;;
    --keymap)
      keymap="$2"
      shift 2
      ;;
    --release-tag)
      release_tag="$2"
      shift 2
      ;;
    --release-url)
      release_url="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
done

case "$mode" in
  ci | release) ;;
  *)
    die "unsupported mode: $mode"
    ;;
esac

case "$target" in
  all | qmk) ;;
  *)
    die "unsupported target: $target"
    ;;
esac

[ -n "$version" ] || version="${GITHUB_REF_NAME:-}"
[ -n "$version" ] || die "--version is required when GITHUB_REF_NAME is not set"

if [ -z "$output" ]; then
  output="$artifacts_dir/manifest.json"
fi

ensure_dir "$artifacts_dir"

if [ "$mode" = "release" ]; then
  require_clean_repo "$META_BUILD_ROOT" "v2_meta_build"
  require_clean_repo "$schema_dir" "v2_flatcc_schema"
  case "$target" in
    all)
      require_clean_repo "$qmk_dir" "v2_qmk_fw"
      require_clean_repo "$module_dir" "v2_module_fw"
      require_clean_repo "$web_dir" "v2_web_app"
      ;;
    qmk)
      require_clean_repo "$qmk_dir" "v2_qmk_fw"
      ;;
  esac
fi

[ -n "$timestamp" ] || timestamp="$(iso_utc_now)"

qmk_firmware_version=""
if [ "$target" = "qmk" ]; then
  [ -n "$keyboard" ] || die "--keyboard is required for --target qmk"
  [ -n "$keymap" ] || die "--keymap is required for --target qmk"
  [ -n "$release_tag" ] || die "--release-tag is required for --target qmk"
  [ -n "$release_url" ] || die "--release-url is required for --target qmk"
  qmk_firmware_version="$(read_qmk_fw_version "$qmk_dir/config.h")"
fi

python3 - \
  "$META_BUILD_ROOT" \
  "$schema_dir" \
  "$web_dir" \
  "$qmk_dir" \
  "$module_dir" \
  "$artifacts_dir" \
  "$output" \
  "$mode" \
  "$target" \
  "$version" \
  "$timestamp" \
  "$keyboard" \
  "$keymap" \
  "$release_tag" \
  "$release_url" \
  "$qmk_firmware_version" <<'PY'
import hashlib
import json
import subprocess
import sys
from pathlib import Path

root = Path(sys.argv[1])
schema_dir = Path(sys.argv[2])
web_dir = Path(sys.argv[3])
qmk_dir = Path(sys.argv[4])
module_dir = Path(sys.argv[5])
artifacts_dir = Path(sys.argv[6])
output_path = Path(sys.argv[7])
mode = sys.argv[8]
target = sys.argv[9]
version = sys.argv[10]
timestamp = sys.argv[11]
keyboard = sys.argv[12]
keymap = sys.argv[13]
release_tag = sys.argv[14]
release_url = sys.argv[15]
qmk_firmware_version = sys.argv[16]


def git_value(repo: Path, *args: str) -> str:
    return subprocess.check_output(["git", "-C", str(repo), *args], text=True).strip()


def dirty(repo: Path) -> bool:
    return bool(git_value(repo, "status", "--porcelain", "--ignore-submodules=none"))


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()

repo_candidates = {"meta_build": root, "v2_flatcc_schema": schema_dir}
if target == "all":
    repo_candidates.update(
        {
            "v2_qmk_fw": qmk_dir,
            "v2_module_fw": module_dir,
            "v2_web_app": web_dir,
        }
    )
elif target == "qmk":
    repo_candidates["v2_qmk_fw"] = qmk_dir

artifacts = []
if artifacts_dir.exists():
    for candidate in sorted(p for p in artifacts_dir.rglob("*") if p.is_file()):
        if candidate.resolve() == output_path.resolve():
            continue
        artifacts.append(
            {
                "name": candidate.name,
                "path": str(candidate.relative_to(artifacts_dir)),
                "size": candidate.stat().st_size,
                "sha256": sha256(candidate),
            }
        )

if mode == "release" and not artifacts:
    raise SystemExit("release manifest requires at least one artifact")

manifest = {
    "manifest_version": 2,
    "release": {
        "mode": mode,
        "version": version,
        "timestamp": timestamp,
    },
    "inputs": {
        name: {
            "commit": git_value(path, "rev-parse", "HEAD"),
            "dirty": dirty(path),
        }
        for name, path in repo_candidates.items()
    },
    "artifacts": artifacts,
}

if target == "qmk":
    uf2_artifacts = [artifact for artifact in artifacts if artifact["name"].endswith(".uf2")]
    if len(uf2_artifacts) != 2:
        raise SystemExit(f"qmk target requires exactly two uf2 artifacts, found {len(uf2_artifacts)}")

    debug_uf2_artifacts = [artifact for artifact in uf2_artifacts if artifact["name"].endswith("_debug.uf2")]
    release_uf2_artifacts = [artifact for artifact in uf2_artifacts if not artifact["name"].endswith("_debug.uf2")]
    if len(debug_uf2_artifacts) != 1:
        raise SystemExit(f"qmk target requires exactly one debug uf2 artifact, found {len(debug_uf2_artifacts)}")
    if len(release_uf2_artifacts) != 1:
        raise SystemExit(f"qmk target requires exactly one release uf2 artifact, found {len(release_uf2_artifacts)}")

    debug_uf2_artifact = debug_uf2_artifacts[0]
    release_uf2_artifact = release_uf2_artifacts[0]
    manifest["qmk"] = {
        "firmware_version": qmk_firmware_version,
        "keyboard": keyboard,
        "keymap": keymap,
        "release_tag": release_tag,
        "release_url": release_url,
        "builds": {
            "release": {
                "uf2": {
                    "name": release_uf2_artifact["name"],
                    "path": release_uf2_artifact["path"],
                    "sha256": release_uf2_artifact["sha256"],
                }
            },
            "debug": {
                "uf2": {
                    "name": debug_uf2_artifact["name"],
                    "path": debug_uf2_artifact["path"],
                    "sha256": debug_uf2_artifact["sha256"],
                }
            },
        },
    }

output_path.parent.mkdir(parents=True, exist_ok=True)
output_path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="ascii")
PY

log "manifest written to $output"
