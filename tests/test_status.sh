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

prestart_output="$(DOCKER_STUB_CONTAINER_STATUS=running "${ROOT}/bin/nightshift-yolo" status --workspace "${WORKDIR}")"
assert_contains "${prestart_output}" 'Last successful launch: none recorded'
assert_contains "${prestart_output}" 'Last generated config exists: no'
assert_contains "${prestart_output}" "Generated config path: ${XDG_STATE_HOME}/nightshift-yolo/"

fallback_state_output="$(env -u XDG_STATE_HOME DOCKER_STUB_CONTAINER_STATUS=running "${ROOT}/bin/nightshift-yolo" status --workspace "${WORKDIR}")"
assert_contains "${fallback_state_output}" 'Last generated config exists: no'
assert_contains "${fallback_state_output}" "Generated config path: ${HOME}/.local/state/nightshift-yolo/"

DOCKER_STUB_CONTAINER_STATUS=running "${ROOT}/bin/nightshift-yolo" start --workspace "${WORKDIR}" >/dev/null

status_output="$(DOCKER_STUB_CONTAINER_STATUS=running "${ROOT}/bin/nightshift-yolo" status --workspace "${WORKDIR}")"
assert_contains "${status_output}" 'Container status: running'
assert_contains "${status_output}" 'Providers: codex, copilot'
assert_contains "${status_output}" 'Budget: mode=daily max=80% reserve=20% billing=subscription calibrate=true snapshot=30m'
assert_contains "${status_output}" 'Last generated config exists: yes'
assert_contains "${status_output}" 'Drift: none'

drift_output="$(NIGHTSHIFT_YOLO_MAX_PERCENT=70 DOCKER_STUB_CONTAINER_STATUS=running "${ROOT}/bin/nightshift-yolo" status --workspace "${WORKDIR}")"
assert_contains "${drift_output}" 'Drift: config, budget'
assert_contains "${drift_output}" 'Current would-be values:'
assert_contains "${drift_output}" 'max=70%'

state_file="$(find "${XDG_STATE_HOME}" -name last-launch.env -print -quit)"
legacy_state="$(mktemp)"
trap 'rm -rf "${WORKDIR}" "${TEST_HOME}" "${FAKE_BIN}" "${DOCKER_STATE}" "${legacy_state}"' EXIT
awk '!/^LAUNCH_IMAGE_ID=/' "${state_file}" > "${legacy_state}"
mv "${legacy_state}" "${state_file}"

legacy_output="$(DOCKER_STUB_CONTAINER_STATUS=running "${ROOT}/bin/nightshift-yolo" status --workspace "${WORKDIR}")"
assert_contains "${legacy_output}" 'Last successful launch:'
assert_contains "${legacy_output}" 'Drift: none'
