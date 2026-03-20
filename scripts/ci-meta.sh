#!/usr/bin/env bash
set -euo pipefail

git submodule status --recursive

test -d v2_flatcc_schema
test -d v2_qmk_fw
test -d v2_module_fw
test -d v2_web_app
test -f Justfile
test -x scripts/sync-schema.sh
test -x scripts/build-local.sh
test -x scripts/generate-manifest.sh
test -x scripts/prepare-qmk-release.sh

echo "meta build sanity OK"
