#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT}/tests/helpers.sh"

WORKDIR="$(mktemp -d)"
TEST_HOME="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}" "${TEST_HOME}"' EXIT

export HOME="${TEST_HOME}"
export XDG_STATE_HOME="${WORKDIR}/state"

mkdir -p "${HOME}/.codex" "${HOME}/.copilot" "${HOME}/.config/gh"

make_repo "${WORKDIR}/active-a" "$(recent_iso 2)"
make_repo "${WORKDIR}/active-b" "$(recent_iso 3)"
make_repo "${WORKDIR}/manual-only" "$(recent_iso 120)"
mkdir -p "${WORKDIR}/active-a/subdir"

env_output="$(
  NIGHTSHIFT_YOLO_CALIBRATE_ENABLED=off \
  NIGHTSHIFT_YOLO_INCLUDE=manual-only \
  "${ROOT}/bin/nightshift-yolo" config --workspace "${WORKDIR}" --codex
)"

assert_contains "${env_output}" 'Providers: codex'
assert_contains "${env_output}" 'calibrate=false'
assert_contains "${env_output}" 'manual-only'

multi_include_output="$(
  NIGHTSHIFT_YOLO_INCLUDE=manual-only:active-a/subdir \
  "${ROOT}/bin/nightshift-yolo" config --workspace "${WORKDIR}" --codex
)"

assert_contains "${multi_include_output}" 'manual-only'
assert_contains "${multi_include_output}" 'active-a'

cli_replace_output="$(
  NIGHTSHIFT_YOLO_INCLUDE=manual-only \
  "${ROOT}/bin/nightshift-yolo" config --workspace "${WORKDIR}" --include active-a/subdir --codex
)"

assert_not_contains "${cli_replace_output}" 'manual-only'

exclude_replace_output="$(
  NIGHTSHIFT_YOLO_EXCLUDE=active-a \
  "${ROOT}/bin/nightshift-yolo" config --workspace "${WORKDIR}" --exclude active-b --codex
)"

assert_contains "${exclude_replace_output}" '  - active-a'
assert_not_contains "${exclude_replace_output}" '  - active-b'

copilot_budget_output="$(
  NIGHTSHIFT_YOLO_COPILOT_MONTHLY_REQUESTS=1200 \
  "${ROOT}/bin/nightshift-yolo" config --workspace "${WORKDIR}" --copilot
)"

assert_contains "${copilot_budget_output}" 'per_provider:'
assert_contains "${copilot_budget_output}" 'copilot: 300'
