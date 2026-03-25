#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT}/tests/helpers.sh"

WORKDIR="$(mktemp -d)"
TEST_HOME="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}" "${TEST_HOME}"' EXIT

export HOME="${TEST_HOME}"
export NIGHTSHIFT_YOLO_BIN_DIR="${WORKDIR}/bin"

mkdir -p "${HOME}/.copilot" "${HOME}/.config/gh"
make_repo "${WORKDIR}/active" "$(recent_iso 2)"

install_output="$(${ROOT}/install.sh)"

assert_contains "${install_output}" "Installed runtime to ${HOME}/.nightshift-yolo"
assert_contains "${install_output}" "${NIGHTSHIFT_YOLO_BIN_DIR}/nightshift-yolo"
assert_contains "${install_output}" "Sample config: ${HOME}/.nightshift-yolo/nightshift-yolo.yaml.sample"

if [[ ! -x "${HOME}/.nightshift-yolo/bin/nightshift-yolo" ]]; then
  echo 'Expected installed launcher binary in ~/.nightshift-yolo/bin/nightshift-yolo' >&2
  exit 1
fi

if [[ ! -x "${HOME}/.nightshift-yolo/scripts/generate-config.sh" ]]; then
  echo 'Expected installed generator script in ~/.nightshift-yolo/scripts/generate-config.sh' >&2
  exit 1
fi

if [[ ! -f "${HOME}/.nightshift-yolo/nightshift-yolo.yaml.sample" ]]; then
  echo 'Expected sample YAML in ~/.nightshift-yolo/nightshift-yolo.yaml.sample' >&2
  exit 1
fi

if [[ -e "${HOME}/.nightshift-yolo/tests" ]]; then
  echo 'Did not expect tests directory in installed runtime.' >&2
  exit 1
fi

if [[ -e "${HOME}/.nightshift-yolo/spec.md" ]]; then
  echo 'Did not expect spec.md in installed runtime.' >&2
  exit 1
fi

if [[ ! -L "${NIGHTSHIFT_YOLO_BIN_DIR}/nightshift-yolo" ]]; then
  echo 'Expected launcher symlink to be created in NIGHTSHIFT_YOLO_BIN_DIR' >&2
  exit 1
fi

target="$(readlink "${NIGHTSHIFT_YOLO_BIN_DIR}/nightshift-yolo")"
if [[ "${target}" != "${HOME}/.nightshift-yolo/bin/nightshift-yolo" ]]; then
  echo "Unexpected launcher symlink target: ${target}" >&2
  exit 1
fi

help_output="$(${NIGHTSHIFT_YOLO_BIN_DIR}/nightshift-yolo help)"
assert_contains "${help_output}" 'Usage:'

cat > "${HOME}/.nightshift-yolo/.nightshift-yolo.yaml" <<'EOF'
providers:
  codex: false
  copilot: true

budget:
  max_percent: 61
  reserve_percent: 13
  billing_mode: api
  calibrate_enabled: false
  snapshot_interval: 45m
  copilot_monthly_requests: 48

projects:
  include: ["active"]
EOF

hidden_config_output="$(${NIGHTSHIFT_YOLO_BIN_DIR}/nightshift-yolo config --workspace "${WORKDIR}")"
assert_contains "${hidden_config_output}" 'Providers: copilot'
assert_contains "${hidden_config_output}" 'Budget: mode=daily max=61% reserve=13% billing=api calibrate=false snapshot=45m'
assert_contains "${hidden_config_output}" 'copilot: 12'
assert_contains "${hidden_config_output}" '  - active'

cat > "${HOME}/.nightshift-yolo/nightshift-yolo.yaml" <<'EOF'
providers:
  codex: true
  copilot: false

budget:
  max_percent: 72
  reserve_percent: 8
  billing_mode: subscription
  calibrate_enabled: true
  snapshot_interval: 2h
  weekly_tokens: 123456

projects:
  include: ["active"]
EOF

visible_config_output="$(${NIGHTSHIFT_YOLO_BIN_DIR}/nightshift-yolo config --workspace "${WORKDIR}")"
assert_contains "${visible_config_output}" 'Providers: codex'
assert_contains "${visible_config_output}" 'Budget: mode=daily max=72% reserve=8% billing=subscription calibrate=true snapshot=2h'
assert_contains "${visible_config_output}" 'weekly_tokens: 123456'
assert_not_contains "${visible_config_output}" 'copilot: 12'

install_output_second="$(${ROOT}/install.sh)"
assert_not_contains "${install_output_second}" 'Sample config:'
assert_contains "$(<"${HOME}/.nightshift-yolo/nightshift-yolo.yaml")" 'max_percent: 72'
assert_contains "$(<"${HOME}/.nightshift-yolo/.nightshift-yolo.yaml")" 'max_percent: 61'
