#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="build-local.sh"
source "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"

mode="local"
target="qmk"
keyboard="cue2keys"
keymap="default"
qmk_profile="debug"
schema_dir="$DEFAULT_SCHEMA_DIR"
web_dir="$DEFAULT_WEB_DIR"
qmk_dir="$DEFAULT_QMK_DIR"
module_dir="$DEFAULT_MODULE_DIR"
qmk_upstream="https://github.com/qmk/qmk_firmware.git"
qmk_ref="master"
qmk_action="compile"
qmk_clean="false"
flatcc_src_dir="${FLATCC_SRC_DIR:-}"
artifacts_dir=""

usage() {
  cat <<'EOF'
Usage: ./scripts/build-local.sh [options]

Options:
  --ci
  --target <qmk|web|module|all>
  --keyboard <name>
  --keymap <name>
  --qmk-profile <debug|release>
  --schema-dir <path>
  --web-dir <path>
  --qmk-dir <path>
  --module-dir <path>
  --qmk-upstream <url>
  --qmk-ref <ref>
  --qmk-action <compile|flash>
  --qmk-clean
  --flatcc-src-dir <path>
  --artifacts-dir <path>
EOF
}

module_vendor_ready() {
  local module_root="$1"

  [ -d "$module_root/vendor/ch32fun/ch32fun" ] &&
    [ -d "$module_root/vendor/ch32fun/minichlink" ] &&
    [ -d "$module_root/vendor/flatcc/include/flatcc" ]
}

ensure_module_vendor_deps() {
  local module_root="$1"

  if [ "$mode" != "local" ] || module_vendor_ready "$module_root"; then
    return 0
  fi

  [ -x "$module_root/tools/prepare-vendor.sh" ] || die "module vendor preparation entrypoint not found: $module_root/tools/prepare-vendor.sh"

  log "preparing v2_module_fw vendor dependencies for local build"
  "$module_root/tools/prepare-vendor.sh"
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --ci)
      mode="ci"
      shift
      ;;
    --target)
      target="$2"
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
    --qmk-profile)
      qmk_profile="$2"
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
    --qmk-upstream)
      qmk_upstream="$2"
      shift 2
      ;;
    --qmk-ref)
      qmk_ref="$2"
      shift 2
      ;;
    --qmk-action)
      qmk_action="$2"
      shift 2
      ;;
    --qmk-clean)
      qmk_clean="true"
      shift
      ;;
    --flatcc-src-dir)
      flatcc_src_dir="$2"
      shift 2
      ;;
    --artifacts-dir)
      artifacts_dir="$2"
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

case "$target" in
  qmk | web | module | all) ;;
  *)
    die "unsupported target: $target"
    ;;
esac

case "$qmk_action" in
  compile | flash) ;;
  *)
    die "unsupported qmk action: $qmk_action"
    ;;
esac

case "$qmk_profile" in
  debug | release) ;;
  *)
    die "unsupported qmk profile: $qmk_profile"
    ;;
esac

if [ "$qmk_action" = "flash" ] && [ "$mode" != "local" ]; then
  die "qmk flash is only supported in local mode"
fi

if [ -z "$artifacts_dir" ]; then
  if [ "$mode" = "ci" ]; then
    artifacts_dir="$DEFAULT_CI_ARTIFACT_DIR"
  else
    artifacts_dir="$DEFAULT_LOCAL_ARTIFACT_DIR"
  fi
fi

case "$artifacts_dir" in
  /*) ;;
  *)
    artifacts_dir="$META_BUILD_ROOT/$artifacts_dir"
    ;;
esac

ensure_dir "$artifacts_dir"

sync_target="$target"
if [ "$target" = "all" ]; then
  sync_target="all"
fi

sync_args=(
  --mode "$mode"
  --target "$sync_target"
  --schema-dir "$schema_dir"
  --web-dir "$web_dir"
  --qmk-dir "$qmk_dir"
  --module-dir "$module_dir"
)

if [ -n "$flatcc_src_dir" ]; then
  sync_args+=(--flatcc-src-dir "$flatcc_src_dir")
fi

"$META_BUILD_ROOT/scripts/sync-schema.sh" "${sync_args[@]}"

if [ "$target" = "web" ] || [ "$target" = "all" ]; then
  log "building web app"
  web_build_args=(--artifact-dir "$artifacts_dir/web")
  if [ "$mode" = "ci" ]; then
    web_build_args+=(--ci)
  fi
  "$web_dir/tools/build-local.sh" "${web_build_args[@]}"
fi

if [ "$target" = "module" ] || [ "$target" = "all" ]; then
  ensure_module_vendor_deps "$module_dir"
  log "building module firmware"
  module_build_args=(--artifact-dir "$artifacts_dir/module")
  if [ "$mode" = "ci" ]; then
    module_build_args+=(--ci)
  fi
  "$module_dir/tools/build-local.sh" "${module_build_args[@]}"
fi

if [ "$target" = "qmk" ] || [ "$target" = "all" ]; then
  flatcc_src_dir="$(find_flatcc_src_dir "$flatcc_src_dir" "$schema_dir")"
  log "running qmk $qmk_action for qmk firmware"
  qmk_build_args=(
    --keyboard "$keyboard"
    --keymap "$keymap"
    --qmk-profile "$qmk_profile"
    --qmk-upstream "$qmk_upstream"
    --qmk-ref "$qmk_ref"
    --qmk-action "$qmk_action"
    --flatcc-src-dir "$flatcc_src_dir"
    --artifact-dir "$artifacts_dir/qmk"
  )
  if [ "$mode" = "ci" ]; then
    qmk_build_args+=(--ci)
  fi
  if [ "$qmk_clean" = "true" ]; then
    qmk_build_args+=(--clean)
  fi
  "$qmk_dir/tools/build-local.sh" "${qmk_build_args[@]}"
fi

log "build orchestration complete"
