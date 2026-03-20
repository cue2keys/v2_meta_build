#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="sync-schema.sh"
source "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"

mode="local"
target="all"
check_only="false"
allow_dirty="false"
schema_dir="$DEFAULT_SCHEMA_DIR"
web_dir="$DEFAULT_WEB_DIR"
qmk_dir="$DEFAULT_QMK_DIR"
module_dir="$DEFAULT_MODULE_DIR"
flatcc_src_dir="${FLATCC_SRC_DIR:-}"
flatcc_bin="${FLATCC_BIN:-}"
flatc_bin="${FLATC_BIN:-flatc}"
schema_out_root="$(schema_out_root_for_dir "$schema_dir")"

usage() {
  cat <<'EOF'
Usage: ./scripts/sync-schema.sh [options]

Options:
  --mode <local|ci|release>
  --target <web|qmk|module|all>
  --check
  --allow-dirty
  --schema-dir <path>
  --web-dir <path>
  --qmk-dir <path>
  --module-dir <path>
  --flatcc-src-dir <path>
  --flatcc-bin <path>
  --flatc-bin <path>
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --mode)
      mode="$2"
      shift 2
      ;;
    --target)
      target="$2"
      shift 2
      ;;
    --check)
      check_only="true"
      shift
      ;;
    --allow-dirty)
      allow_dirty="true"
      shift
      ;;
    --schema-dir)
      schema_dir="$2"
      schema_out_root="$(schema_out_root_for_dir "$schema_dir")"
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
    --flatcc-src-dir)
      flatcc_src_dir="$2"
      shift 2
      ;;
    --flatcc-bin)
      flatcc_bin="$2"
      shift 2
      ;;
    --flatc-bin)
      flatc_bin="$2"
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
  local | ci | release) ;;
  *)
    die "unsupported mode: $mode"
    ;;
esac

case "$target" in
  web | qmk | module | all) ;;
  *)
    die "unsupported target: $target"
    ;;
esac

ensure_tool rsync
ensure_tool git
ensure_tool "$flatc_bin"

need_ts="false"
need_c="false"

case "$target" in
  web)
    need_ts="true"
    ;;
  qmk | module)
    need_c="true"
    ;;
  all)
    need_ts="true"
    need_c="true"
    ;;
esac

if [ "$need_c" = "true" ]; then
  flatcc_src_dir="$(find_flatcc_src_dir "$flatcc_src_dir" "$schema_dir")"
  flatcc_bin="$(ensure_flatcc_bin "$flatcc_bin" "$flatcc_src_dir" "$schema_dir")"
fi

if [ "$mode" != "local" ]; then
  require_clean_repo "$META_BUILD_ROOT" "v2_meta_build"
  require_clean_repo "$schema_dir" "v2_flatcc_schema"
  case "$target" in
    web)
      require_clean_repo "$web_dir" "v2_web_app"
      ;;
    qmk)
      require_clean_repo "$qmk_dir" "v2_qmk_fw"
      ;;
    module)
      require_clean_repo "$module_dir" "v2_module_fw"
      ;;
    all)
      require_clean_repo "$web_dir" "v2_web_app"
      require_clean_repo "$qmk_dir" "v2_qmk_fw"
      require_clean_repo "$module_dir" "v2_module_fw"
      ;;
  esac
fi

generate_args=()
if [ "$need_ts" = "true" ]; then
  generate_args+=(--ts-out "$schema_out_root/ts" --flatc-bin "$flatc_bin")
fi
if [ "$need_c" = "true" ]; then
  generate_args+=(--c-out "$schema_out_root/c" --flatcc-bin "$flatcc_bin")
fi

log "generating schema outputs for target=$target mode=$mode"
"$schema_dir/tools/generate.sh" "${generate_args[@]}"

sync_or_check() {
  local src="$1"
  local dest="$2"
  local label="$3"

  if [ "$check_only" = "true" ]; then
    check_dir_sync "$src" "$dest" "$label"
  else
    sync_generated_dir "$src" "$dest"
  fi
}

if [ "$target" = "web" ] || [ "$target" = "all" ]; then
  sync_or_check "$schema_out_root/ts" "$web_dir/src/generated" "v2_web_app/src/generated"
fi

if [ "$target" = "qmk" ] || [ "$target" = "all" ]; then
  qmk_c_stage="$(mktemp_dir)"
  trap 'rm -rf "$qmk_c_stage"' EXIT
  rsync -a "$schema_out_root/c/module"/ "$qmk_c_stage"/
  rsync -a "$schema_out_root/c/pendant"/ "$qmk_c_stage"/
  sync_or_check "$qmk_c_stage" "$qmk_dir/generated/include" "v2_qmk_fw/generated/include"
fi

if [ "$target" = "module" ] || [ "$target" = "all" ]; then
  sync_or_check "$schema_out_root/c/module" "$module_dir/generated/include" "v2_module_fw/generated/include"
fi

log "schema sync complete"
