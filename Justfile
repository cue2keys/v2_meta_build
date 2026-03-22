set shell := ["bash", "-euo", "pipefail", "-c"]

schema-sync target="all":
  ./scripts/sync-schema.sh --mode local --target {{target}}

schema-check:
  ./scripts/sync-schema.sh --mode ci --target all --check

install-hooks:
  ./scripts/install-hooks.sh

format:
  ./scripts/format-workspace.sh
  
format-check:
  ./scripts/format-workspace.sh --check

build-local target="qmk" keyboard="cue2keys" keymap="default" qmk_profile="debug" qmk_action="compile" qmk_clean="false":
  ./scripts/build-local.sh --target {{target}} --keyboard {{keyboard}} --keymap {{keymap}} --qmk-profile {{qmk_profile}} --qmk-action {{qmk_action}} {{ if qmk_clean == "true" { "--qmk-clean" } else { "" } }}

build-ci target="qmk" keyboard="cue2keys" keymap="default" qmk_profile="debug" qmk_action="compile" qmk_clean="false":
  ./scripts/build-local.sh --ci --target {{target}} --keyboard {{keyboard}} --keymap {{keymap}} --qmk-profile {{qmk_profile}} --qmk-action {{qmk_action}} {{ if qmk_clean == "true" { "--qmk-clean" } else { "" } }}

qmk-flash keyboard="cue2keys" keymap="default":
  just build-local qmk {{keyboard}} {{keymap}} debug flash

qmk-flash-clean keyboard="cue2keys" keymap="default":
  just build-local qmk {{keyboard}} {{keymap}} debug flash true

release-manifest version:
  ./scripts/generate-manifest.sh --mode release --version {{version}} --artifacts-dir .out/release

web-app-dev:
  just schema-sync
  cd v2_web_app && mise dev

clean:
  rm -rf .out
  rm -rf .work
