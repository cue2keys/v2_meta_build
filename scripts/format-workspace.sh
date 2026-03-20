#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="format-workspace.sh"
source "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"

mode="all"

usage() {
  cat <<'EOF'
Usage: ./scripts/format-workspace.sh [--check]
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --check)
      mode="check"
      shift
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

run_mode="--all"
if [ "$mode" = "check" ]; then
  run_mode="--check"
fi

"$META_BUILD_ROOT/scripts/format.sh" "$run_mode"
"$DEFAULT_SCHEMA_DIR/tools/format.sh" "$run_mode"
"$DEFAULT_MODULE_DIR/tools/format.sh" "$run_mode"
"$DEFAULT_QMK_DIR/tools/format.sh" "$run_mode"
"$DEFAULT_WEB_DIR/tools/format.sh" "$run_mode"

if [ "$mode" = "check" ]; then
  log "workspace formatting check passed"
else
  log "workspace formatting complete"
fi
