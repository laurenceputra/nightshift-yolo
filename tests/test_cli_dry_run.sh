#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT}/tests/helpers.sh"

WORKDIR="$(mktemp -d)"
TEST_HOME="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}" "${TEST_HOME}"' EXIT

export HOME="${TEST_HOME}"
export XDG_STATE_HOME="${WORKDIR}/state"

mkdir -p "${HOME}/.codex" "${HOME}/.copilot" "${HOME}/.config/gh" "${HOME}/.ssh"
touch "${HOME}/.gitconfig" "${HOME}/.ssh/config" "${HOME}/.ssh/known_hosts"

make_repo "${WORKDIR}/active" "$(recent_iso 5)"

output="$(${ROOT}/bin/nightshift-yolo start --workspace "${WORKDIR}" --copilot --dry-run)"

assert_contains "${output}" 'Event: config.generated'
assert_contains "${output}" 'Event status: ready'
assert_contains "${output}" 'Providers enabled: copilot'
assert_contains "${output}" 'Provider preference: copilot'
assert_contains "${output}" 'Budget mode: daily'
assert_contains "${output}" 'Budget max percent: 80%'
assert_contains "${output}" 'Budget reserve percent: 20%'
assert_contains "${output}" 'Budget billing mode: subscription'
assert_contains "${output}" 'Budget calibrate enabled: true'
assert_contains "${output}" 'Budget snapshot interval: 30m'
assert_contains "${output}" 'Generated config status: not written (start --dry-run is side-effect free)'
assert_contains "${output}" 'Project count: 1'
assert_contains "${output}" 'Planned Docker command: docker run'
assert_contains "${output}" '/.copilot:/home/nightshift/.copilot'
assert_contains "${output}" '/.config/gh:/home/nightshift/.config/gh'
assert_contains "${output}" '/home/nightshift/.ssh'

ignore_output="$(${ROOT}/bin/nightshift-yolo start --workspace "${WORKDIR}" --copilot --dry-run --ignore-budget)"
assert_contains "${ignore_output}" 'NIGHTSHIFT_YOLO_IGNORE_BUDGET=true'
assert_contains "${ignore_output}" 'NIGHTSHIFT_YOLO_ENABLED_PROVIDERS=copilot'
