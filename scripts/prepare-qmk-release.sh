#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="prepare-qmk-release.sh"
source "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"

release_artifacts_dir=""
debug_artifacts_dir=""
release_dir=""
qmk_dir="$DEFAULT_QMK_DIR"
schema_dir="$DEFAULT_SCHEMA_DIR"
keyboard="cue2keys"
keymap="default"
repo_slug=""
timestamp=""
github_output=""

usage() {
  cat <<'EOF'
Usage: ./scripts/prepare-qmk-release.sh [options]

Options:
  --release-artifact-dir <path>
  --debug-artifact-dir <path>
  --release-dir <path>
  --qmk-dir <path>
  --schema-dir <path>
  --keyboard <name>
  --keymap <name>
  --repo <owner/name>
  --timestamp <value>
  --github-output <path>
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --artifacts-dir)
      release_artifacts_dir="$2"
      shift 2
      ;;
    --release-artifact-dir)
      release_artifacts_dir="$2"
      shift 2
      ;;
    --debug-artifact-dir)
      debug_artifacts_dir="$2"
      shift 2
      ;;
    --release-dir)
      release_dir="$2"
      shift 2
      ;;
    --qmk-dir)
      qmk_dir="$2"
      shift 2
      ;;
    --schema-dir)
      schema_dir="$2"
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
    --repo)
      repo_slug="$2"
      shift 2
      ;;
    --timestamp)
      timestamp="$2"
      shift 2
      ;;
    --github-output)
      github_output="$2"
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

[ -n "$release_artifacts_dir" ] || die "--release-artifact-dir is required"
[ -n "$debug_artifacts_dir" ] || die "--debug-artifact-dir is required"
[ -n "$release_dir" ] || die "--release-dir is required"
[ -n "$repo_slug" ] || die "--repo is required"
[ -d "$release_artifacts_dir" ] || die "release artifact dir does not exist: $release_artifacts_dir"
[ -d "$debug_artifacts_dir" ] || die "debug artifact dir does not exist: $debug_artifacts_dir"

[ -n "$timestamp" ] || timestamp="$(compact_utc_now)"
fw_version="$(read_qmk_fw_version "$qmk_dir/config.h")"
release_tag="${fw_version}-${timestamp}"
release_url="https://github.com/${repo_slug}/releases/tag/${release_tag}"
mapfile -t release_uf2_candidates < <(find "$release_artifacts_dir" -maxdepth 1 -type f -name '*.uf2' | sort)
[ "${#release_uf2_candidates[@]}" -eq 1 ] || die "expected exactly one uf2 artifact in $release_artifacts_dir, found ${#release_uf2_candidates[@]}"
release_uf2_source="${release_uf2_candidates[0]}"

mapfile -t debug_uf2_candidates < <(find "$debug_artifacts_dir" -maxdepth 1 -type f -name '*.uf2' | sort)
[ "${#debug_uf2_candidates[@]}" -eq 1 ] || die "expected exactly one uf2 artifact in $debug_artifacts_dir, found ${#debug_uf2_candidates[@]}"
debug_uf2_source="${debug_uf2_candidates[0]}"

release_uf2_name="${keyboard}_${keymap}_${fw_version}.uf2"
debug_uf2_name="${keyboard}_${keymap}_${fw_version}_debug.uf2"
manifest_name="manifest.json"

ensure_dir "$release_dir"
find "$release_dir" -mindepth 1 -maxdepth 1 -type f -delete
cp "$release_uf2_source" "$release_dir/$release_uf2_name"
cp "$debug_uf2_source" "$release_dir/$debug_uf2_name"

"$META_BUILD_ROOT/scripts/generate-manifest.sh" \
  --mode release \
  --target qmk \
  --version "$release_tag" \
  --artifacts-dir "$release_dir" \
  --output "$release_dir/$manifest_name" \
  --schema-dir "$schema_dir" \
  --qmk-dir "$qmk_dir" \
  --timestamp "$(iso_utc_now)" \
  --keyboard "$keyboard" \
  --keymap "$keymap" \
  --release-tag "$release_tag" \
  --release-url "$release_url"

if [ -n "$github_output" ]; then
  {
    printf 'fw_version=%s\n' "$fw_version"
    printf 'release_tag=%s\n' "$release_tag"
    printf 'release_url=%s\n' "$release_url"
    printf 'uf2_name=%s\n' "$release_uf2_name"
    printf 'release_uf2_name=%s\n' "$release_uf2_name"
    printf 'debug_uf2_name=%s\n' "$debug_uf2_name"
    printf 'manifest_name=%s\n' "$manifest_name"
  } >>"$github_output"
fi

log "prepared qmk release assets in $release_dir"
