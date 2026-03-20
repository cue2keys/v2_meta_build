#!/usr/bin/env bash

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/paths.sh"

SCRIPT_NAME="${SCRIPT_NAME:-$(basename "$0")}"

log() {
  printf '[%s] %s\n' "$SCRIPT_NAME" "$*"
}

warn() {
  printf '[%s] warning: %s\n' "$SCRIPT_NAME" "$*" >&2
}

die() {
  printf '[%s] error: %s\n' "$SCRIPT_NAME" "$*" >&2
  exit 1
}

ensure_tool() {
  local tool="$1"
  command -v "$tool" >/dev/null 2>&1 || die "required tool not found: $tool"
}

ensure_dir() {
  mkdir -p "$1"
}

mktemp_dir() {
  mktemp -d "${TMPDIR:-/tmp}/cue2keys.XXXXXX"
}

is_repo_dirty() {
  local repo="$1"
  [ -n "$(git -C "$repo" status --porcelain --ignore-submodules=none)" ]
}

require_clean_repo() {
  local repo="$1"
  local label="$2"
  if is_repo_dirty "$repo"; then
    die "$label must be clean for this mode: $repo"
  fi
}

sync_dir() {
  local src="$1"
  local dest="$2"
  ensure_dir "$dest"
  rsync -a --delete "$src"/ "$dest"/
}

sync_generated_dir() {
  local src="$1"
  local dest="$2"
  ensure_dir "$dest"
  rsync -a --delete --checksum --no-times --omit-dir-times "$src"/ "$dest"/
}

check_dir_sync() {
  local src="$1"
  local dest="$2"
  local label="$3"
  local diff_output

  ensure_dir "$dest"
  if diff_output="$(diff -ruN "$src" "$dest")"; then
    return 0
  fi
  if [ -n "$diff_output" ]; then
    printf '%s\n' "$diff_output" >&2
    die "$label is stale"
  fi
}

schema_out_root_for_dir() {
  local schema_dir="${1:-$DEFAULT_SCHEMA_DIR}"
  printf '%s\n' "$schema_dir/out"
}

default_flatcc_src_dir_for_schema_dir() {
  local schema_dir="${1:-$DEFAULT_SCHEMA_DIR}"
  printf '%s\n' "$schema_dir/vendor/flatcc"
}

default_flatcc_bin_for_schema_dir() {
  local schema_dir="${1:-$DEFAULT_SCHEMA_DIR}"
  printf '%s\n' "$(default_flatcc_src_dir_for_schema_dir "$schema_dir")/bin/flatcc"
}

legacy_flatcc_src_dir() {
  printf '%s\n' "$LEGACY_FLATCC_SRC_DIR"
}

legacy_flatcc_bin() {
  printf '%s\n' "$LEGACY_FLATCC_BIN"
}

find_flatcc_src_dir() {
  local explicit="${1:-}"
  local schema_dir="${2:-$DEFAULT_SCHEMA_DIR}"
  local default_dir
  local legacy_dir

  default_dir="$(default_flatcc_src_dir_for_schema_dir "$schema_dir")"
  legacy_dir="$(legacy_flatcc_src_dir)"

  if [ -n "$explicit" ]; then
    [ -d "$explicit" ] || die "flatcc source dir does not exist: $explicit"
    printf '%s\n' "$explicit"
    return 0
  fi

  if [ -d "$default_dir" ]; then
    printf '%s\n' "$default_dir"
    return 0
  fi

  if [ "$legacy_dir" != "$default_dir" ] && [ -d "$legacy_dir" ]; then
    warn "using legacy flatcc checkout at $legacy_dir; migrate it to $default_dir"
    printf '%s\n' "$legacy_dir"
    return 0
  fi

  die "flatcc source checkout not found; clone it to $default_dir or pass --flatcc-src-dir"
}

ensure_flatcc_bin() {
  local explicit="${1:-}"
  local flatcc_src_dir="${2:-}"
  local schema_dir="${3:-$DEFAULT_SCHEMA_DIR}"
  local default_bin
  local legacy_bin_path

  default_bin="$(default_flatcc_bin_for_schema_dir "$schema_dir")"
  legacy_bin_path="$(legacy_flatcc_bin)"

  if [ -n "$explicit" ]; then
    [ -x "$explicit" ] || die "flatcc compiler not found or not executable: $explicit"
    printf '%s\n' "$explicit"
    return 0
  fi

  if [ -x "$default_bin" ]; then
    printf '%s\n' "$default_bin"
    return 0
  fi

  if [ "$legacy_bin_path" != "$default_bin" ] && [ -x "$legacy_bin_path" ]; then
    warn "using legacy flatcc binary at $legacy_bin_path; migrate it to $default_bin"
    printf '%s\n' "$legacy_bin_path"
    return 0
  fi

  if [ -n "$flatcc_src_dir" ] && [ -d "$flatcc_src_dir" ]; then
    log "building flatcc compiler from $flatcc_src_dir"
    (
      cd "$flatcc_src_dir"
      ./scripts/initbuild.sh make
      ./scripts/build.sh
    )
    [ -x "$flatcc_src_dir/bin/flatcc" ] || die "failed to build flatcc compiler"
    printf '%s\n' "$flatcc_src_dir/bin/flatcc"
    return 0
  fi

  die "flatcc compiler not found; build it under $default_bin or provide --flatcc-bin/--flatcc-src-dir"
}

iso_utc_now() {
  date -u +"%Y-%m-%dT%H:%M:%SZ"
}

compact_utc_now() {
  date -u +"%Y%m%dT%H%M%SZ"
}

read_qmk_fw_version() {
  local config_path="$1"

  [ -f "$config_path" ] || die "qmk config not found: $config_path"

  python3 - "$config_path" <<'PY'
import re
import sys
from pathlib import Path

config_path = Path(sys.argv[1])
pattern = re.compile(r'^\s*#define\s+FW_VERSION\s+"([^"]+)"(?:\s*//.*)?\s*$')

for line in config_path.read_text(encoding="utf-8").splitlines():
    match = pattern.match(line)
    if match:
        print(match.group(1))
        raise SystemExit(0)

raise SystemExit(f"FW_VERSION not found in {config_path}")
PY
}

git_head() {
  git -C "$1" rev-parse HEAD
}
