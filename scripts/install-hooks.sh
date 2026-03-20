#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="install-hooks.sh"
source "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"

declare -a repo_keys=(meta schema module qmk web)

usage() {
  cat <<'EOF'
Usage: ./scripts/install-hooks.sh
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
done

repo_dir_for() {
  case "$1" in
    meta)
      printf '%s\n' "$META_BUILD_ROOT"
      ;;
    schema)
      printf '%s\n' "$DEFAULT_SCHEMA_DIR"
      ;;
    module)
      printf '%s\n' "$DEFAULT_MODULE_DIR"
      ;;
    qmk)
      printf '%s\n' "$DEFAULT_QMK_DIR"
      ;;
    web)
      printf '%s\n' "$DEFAULT_WEB_DIR"
      ;;
    *)
      die "unsupported repo key: $1"
      ;;
  esac
}

for repo_key in "${repo_keys[@]}"; do
  repo_dir="$(repo_dir_for "$repo_key")"
  hook_file="$repo_dir/.githooks/pre-commit"

  git -C "$repo_dir" rev-parse --show-toplevel >/dev/null 2>&1 || die "repo not found for $repo_key: $repo_dir"
  [ -x "$hook_file" ] || die "tracked hook is missing or not executable: $hook_file"

  git -C "$repo_dir" config core.hooksPath .githooks
  log "configured $repo_key hooksPath -> .githooks"
done
