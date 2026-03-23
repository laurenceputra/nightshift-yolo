#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT}/tests/helpers.sh"

WORKDIR="$(mktemp -d)"
TEST_HOME="$(mktemp -d)"
FAKE_BIN="$(mktemp -d)"
DOCKER_STATE="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}" "${TEST_HOME}" "${FAKE_BIN}" "${DOCKER_STATE}"' EXIT

export HOME="${TEST_HOME}"
export XDG_STATE_HOME="${WORKDIR}/state"
export PATH="${FAKE_BIN}:${PATH}"
export DOCKER_STUB_STATE="${DOCKER_STATE}"

mkdir -p "${HOME}/.codex" "${HOME}/.copilot" "${HOME}/.config/gh"
make_repo "${WORKDIR}/active" "$(recent_iso 2)"

cat > "${FAKE_BIN}/docker" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
state="${DOCKER_STUB_STATE:?}"
image_id="${DOCKER_STUB_IMAGE_ID:-sha256:status-image}"
container_file="${state}/container-status"

case "${1:-}" in
  info)
    exit 0
    ;;
  image)
    shift
    if [[ "${1:-}" != 'inspect' ]]; then
      exit 1
    fi
    shift
    if [[ "${1:-}" == '--format' ]]; then
      printf '%s\n' "${image_id}"
      exit 0
    fi
    printf '[]\n'
    exit 0
    ;;
  container)
    shift
    if [[ "${1:-}" != 'inspect' ]]; then
      exit 1
    fi
    shift
    if [[ ! -f "${container_file}" ]]; then
      exit 1
    fi
    status="$(<"${container_file}")"
    if [[ "${1:-}" == '--format' ]]; then
      printf '%s\n' "${status}"
    else
      printf '{"State":{"Status":"%s"}}\n' "${status}"
    fi
    exit 0
    ;;
  run)
    printf '%s\n' "${DOCKER_STUB_CONTAINER_STATUS:-running}" > "${container_file}"
    exit 0
    ;;
  rm)
    rm -f "${container_file}"
    exit 0
    ;;
  logs)
    printf 'fake logs\n'
    exit 0
    ;;
esac
exit 0
EOF

cat > "${FAKE_BIN}/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == 'auth' && "${2:-}" == 'status' ]]; then
  exit 0
fi
exit 0
EOF

chmod +x "${FAKE_BIN}/docker" "${FAKE_BIN}/gh"

DOCKER_STUB_CONTAINER_STATUS=running "${ROOT}/bin/nightshift-yolo" start --workspace "${WORKDIR}" >/dev/null

state_file="$(find "${XDG_STATE_HOME}/nightshift-yolo" -name last-launch.env -print -quit)"
launch_projects_file="$(find "${XDG_STATE_HOME}/nightshift-yolo" -name last-launch-projects.txt -print -quit)"
target_config="$(find "${XDG_STATE_HOME}/nightshift-yolo" -path '*/home/.config/nightshift/config.yaml' -print -quit)"
config_hash="$(sha256sum "${target_config}" | cut -d' ' -f1)"
container_name="nightshift-yolo-$(basename "${WORKDIR}")-$(printf '%s' "${WORKDIR}" | sha256sum | cut -c1-12)"
state_contents="$(<"${state_file}")"

assert_contains "${state_contents}" 'LAUNCH_RUNTIME_WORKSPACE='
assert_contains "${state_contents}" 'LAUNCH_RUNTIME_CONTAINER='
assert_contains "${state_contents}" 'LAUNCH_RUNTIME_CONFIG_HASH='
assert_contains "${state_contents}" 'LAUNCH_RUNTIME_IMAGE_REF='
assert_contains "${state_contents}" 'LAUNCH_RUNTIME_IMAGE_ID='
assert_contains "${state_contents}" 'LAUNCH_PROVIDER_ENABLED='
assert_contains "${state_contents}" 'LAUNCH_WORKSPACE='
assert_contains "${state_contents}" 'LAUNCH_CONTAINER='
assert_contains "${state_contents}" 'LAUNCH_AT='
assert_contains "${state_contents}" 'LAUNCH_CONFIG_HASH='
assert_contains "${state_contents}" 'LAUNCH_IMAGE_REF='
assert_contains "${state_contents}" 'LAUNCH_IMAGE_ID='
assert_contains "${state_contents}" 'LAUNCH_ENABLED_PROVIDERS='

# shellcheck disable=SC1090
source "${state_file}"
[[ "${LAUNCH_RUNTIME_WORKSPACE}" == "${WORKDIR}" ]] || { echo 'Expected normalized launch workspace to match.' >&2; exit 1; }
[[ "${LAUNCH_RUNTIME_CONTAINER}" == "${container_name}" ]] || { echo 'Expected normalized launch container to match.' >&2; exit 1; }
[[ "${LAUNCH_RUNTIME_CONFIG_HASH}" == "${config_hash}" ]] || { echo 'Expected normalized launch config hash to match.' >&2; exit 1; }
[[ "${LAUNCH_RUNTIME_IMAGE_REF}" == 'nightshift-yolo:local' ]] || { echo 'Expected normalized launch image ref to match.' >&2; exit 1; }
[[ "${LAUNCH_RUNTIME_IMAGE_ID}" == 'sha256:status-image' ]] || { echo 'Expected normalized launch image id to match.' >&2; exit 1; }
[[ "${LAUNCH_PROVIDER_ENABLED}" == 'codex,copilot' ]] || { echo 'Expected normalized enabled providers to match.' >&2; exit 1; }
[[ "${LAUNCH_WORKSPACE}" == "${WORKDIR}" ]] || { echo 'Expected legacy launch workspace to match.' >&2; exit 1; }
[[ "${LAUNCH_CONTAINER}" == "${container_name}" ]] || { echo 'Expected legacy launch container to match.' >&2; exit 1; }
[[ "${LAUNCH_CONFIG_HASH}" == "${config_hash}" ]] || { echo 'Expected legacy launch config hash to match.' >&2; exit 1; }
[[ "${LAUNCH_IMAGE_REF}" == 'nightshift-yolo:local' ]] || { echo 'Expected legacy launch image ref to match.' >&2; exit 1; }
[[ "${LAUNCH_IMAGE_ID}" == 'sha256:status-image' ]] || { echo 'Expected legacy launch image id to match.' >&2; exit 1; }
[[ "${LAUNCH_ENABLED_PROVIDERS}" == 'codex,copilot' ]] || { echo 'Expected legacy enabled providers to match.' >&2; exit 1; }

status_output="$(DOCKER_STUB_CONTAINER_STATUS=running "${ROOT}/bin/nightshift-yolo" status --workspace "${WORKDIR}")"
assert_contains "${status_output}" 'Container status: running'
assert_contains "${status_output}" 'Last launch event: start.launch'
assert_contains "${status_output}" 'Last launch status: success'
assert_contains "${status_output}" 'Providers enabled: codex, copilot'
assert_contains "${status_output}" 'Budget mode: daily'
assert_contains "${status_output}" 'Budget max percent: 80%'
assert_contains "${status_output}" 'Last generated config exists: yes'
assert_contains "${status_output}" 'Drift status: none'

drift_output="$(NIGHTSHIFT_YOLO_MAX_PERCENT=70 DOCKER_STUB_CONTAINER_STATUS=running "${ROOT}/bin/nightshift-yolo" status --workspace "${WORKDIR}")"
assert_contains "${drift_output}" 'Drift status: config_hash, budget'
assert_contains "${drift_output}" 'Current would-be values:'
assert_contains "${drift_output}" 'Budget max percent: 70%'

cat > "${state_file}" <<EOF
LAUNCH_WORKSPACE=${WORKDIR}
LAUNCH_CONTAINER=nightshift-yolo-$(basename "${WORKDIR}")-$(printf '%s' "${WORKDIR}" | sha256sum | cut -c1-12)
LAUNCH_AT=2026-03-23T00:00:00Z
LAUNCH_CONFIG_HASH=${config_hash}
LAUNCH_IMAGE_REF=nightshift-yolo:local
LAUNCH_IMAGE_ID=sha256:status-image
LAUNCH_BUDGET_MODE=daily
LAUNCH_BUDGET_MAX_PERCENT=80
LAUNCH_BUDGET_RESERVE_PERCENT=20
LAUNCH_BUDGET_BILLING_MODE=subscription
LAUNCH_BUDGET_CALIBRATE_ENABLED=true
LAUNCH_BUDGET_SNAPSHOT_INTERVAL=30m
LAUNCH_PROVIDER_PREFERENCE=codex,copilot
LAUNCH_ENABLED_PROVIDERS=codex,copilot
LAUNCH_PROJECT_COUNT=1
EOF
printf 'active\n' > "${launch_projects_file}"

compat_output="$(DOCKER_STUB_CONTAINER_STATUS=running "${ROOT}/bin/nightshift-yolo" status --workspace "${WORKDIR}")"
assert_contains "${compat_output}" 'Last launch event: start.launch'
assert_contains "${compat_output}" 'Last launch status: success'
assert_contains "${compat_output}" 'Last successful launch: 2026-03-23T00:00:00Z'
assert_contains "${compat_output}" 'Providers enabled: codex, copilot'
