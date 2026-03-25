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

cp "${HOME}/.nightshift-yolo/nightshift-yolo.yaml.sample" "${HOME}/.nightshift-yolo/.nightshift-yolo.yaml"
discovered_config_output="$(${NIGHTSHIFT_YOLO_BIN_DIR}/nightshift-yolo config --workspace "${WORKDIR}")"
assert_contains "${discovered_config_output}" 'Providers: copilot'
assert_contains "${discovered_config_output}" 'Budget: mode=daily max=80% reserve=20% billing=subscription calibrate=true snapshot=30m'
assert_contains "${discovered_config_output}" 'copilot: 300'

printf 'visible-preserved-config\n' > "${HOME}/.nightshift-yolo/nightshift-yolo.yaml"
printf 'hidden-preserved-config\n' > "${HOME}/.nightshift-yolo/.nightshift-yolo.yaml"
install_output_second="$(${ROOT}/install.sh)"
assert_not_contains "${install_output_second}" 'Sample config:'
assert_contains "$(<"${HOME}/.nightshift-yolo/nightshift-yolo.yaml")" 'visible-preserved-config'
assert_contains "$(<"${HOME}/.nightshift-yolo/.nightshift-yolo.yaml")" 'hidden-preserved-config'
