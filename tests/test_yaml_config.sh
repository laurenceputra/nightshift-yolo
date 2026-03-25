#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT}/tests/helpers.sh"

WORKDIR="$(mktemp -d)"
TEST_HOME="$(mktemp -d)"
CONFIG_FILE="$(mktemp)"
trap 'rm -rf "${WORKDIR}" "${TEST_HOME}" "${CONFIG_FILE}"' EXIT

export HOME="${TEST_HOME}"
export XDG_STATE_HOME="${WORKDIR}/state"

mkdir -p "${HOME}/.codex" "${HOME}/.copilot" "${HOME}/.config/gh" "${HOME}/.ssh"
touch "${HOME}/.gitconfig" "${HOME}/.ssh/config" "${HOME}/.ssh/known_hosts"

make_repo "${WORKDIR}/active-a" "$(recent_iso 2)"
make_repo "${WORKDIR}/active-b" "$(recent_iso 3)"

cat > "${CONFIG_FILE}" <<'EOF'
providers:
  codex: false
  copilot: true

budget:
  max_percent: 70
  reserve_percent: 10
  billing_mode: api
  calibrate_enabled: false
  snapshot_interval: 45m
  weekly_tokens: 900000
  copilot_monthly_requests: 1200

projects:
  include: ["active-a"]
  exclude: ["active-b"]

run:
  ignore_budget: true
EOF

yaml_output="$("${ROOT}/bin/nightshift-yolo" config --workspace "${WORKDIR}" --config-file "${CONFIG_FILE}")"
assert_contains "${yaml_output}" 'Providers: copilot'
assert_contains "${yaml_output}" 'Budget: mode=daily max=70% reserve=10% billing=api calibrate=false snapshot=45m'
assert_contains "${yaml_output}" 'weekly_tokens: 900000'
assert_contains "${yaml_output}" 'copilot: 300'
assert_contains "${yaml_output}" '  - active-a'
assert_not_contains "${yaml_output}" '  - active-b'

dry_run_output="$("${ROOT}/bin/nightshift-yolo" start --workspace "${WORKDIR}" --config-file "${CONFIG_FILE}" --dry-run)"
assert_contains "${dry_run_output}" 'NIGHTSHIFT_YOLO_IGNORE_BUDGET=true'
assert_contains "${dry_run_output}" 'NIGHTSHIFT_YOLO_ENABLED_PROVIDERS=copilot'

env_override_output="$(
  NIGHTSHIFT_YOLO_MAX_PERCENT=85 \
  "${ROOT}/bin/nightshift-yolo" config --workspace "${WORKDIR}" --config-file "${CONFIG_FILE}"
)"
assert_contains "${env_override_output}" 'Budget: mode=daily max=85% reserve=10% billing=api calibrate=false snapshot=45m'

cli_override_output="$(
  NIGHTSHIFT_YOLO_MAX_PERCENT=85 \
  "${ROOT}/bin/nightshift-yolo" config --workspace "${WORKDIR}" --config-file "${CONFIG_FILE}" --max-percent 90
)"
assert_contains "${cli_override_output}" 'Budget: mode=daily max=90% reserve=10% billing=api calibrate=false snapshot=45m'

sample_output="$("${ROOT}/bin/nightshift-yolo" config --workspace "${WORKDIR}" --config-file "${ROOT}/nightshift-yolo.yaml.sample")"
assert_contains "${sample_output}" 'Providers: copilot'
assert_contains "${sample_output}" 'Budget: mode=daily max=80% reserve=20% billing=subscription calibrate=true snapshot=30m'
assert_contains "${sample_output}" 'copilot: 300'
assert_contains "${sample_output}" '  - active-a'
assert_contains "${sample_output}" '  - active-b'
