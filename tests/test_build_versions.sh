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

mkdir -p "${HOME}/.codex"
make_repo "${WORKDIR}/active" "$(recent_iso 2)"

cat > "${FAKE_BIN}/docker" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
state="${DOCKER_STUB_STATE:?}"
log_file="${state}/docker-build.log"
container_file="${state}/container-status"
image_file="${state}/image-built"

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
    if [[ ! -f "${image_file}" ]]; then
      exit 1
    fi
    if [[ "${1:-}" == '--format' ]]; then
      format="${2:-}"
      case "${format}" in
        '{{.Id}}')
          printf 'sha256:build-image\n'
          ;;
        *nightshift-version*)
          printf '%s\n' "${NIGHTSHIFT_YOLO_NIGHTSHIFT_VERSION}"
          ;;
        *codex-version*)
          printf '%s\n' "${NIGHTSHIFT_YOLO_CODEX_VERSION}"
          ;;
        *copilot-version*)
          printf '%s\n' "${NIGHTSHIFT_YOLO_COPILOT_VERSION}"
          ;;
        *)
          printf 'stub-value\n'
          ;;
      esac
      exit 0
    fi
    printf '[]\n'
    exit 0
    ;;
  build)
    printf '%s\n' "$*" > "${log_file}"
    touch "${image_file}"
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
    printf 'running\n' > "${container_file}"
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
  exit 1
fi
exit 0
EOF

chmod +x "${FAKE_BIN}/docker" "${FAKE_BIN}/gh"

"${ROOT}/bin/nightshift-yolo" start --workspace "${WORKDIR}" --codex >/dev/null

build_log="$(<"${DOCKER_STATE}/docker-build.log")"
assert_contains "${build_log}" '--pull'
assert_contains "${build_log}" "--build-arg NIGHTSHIFT_VERSION=${NIGHTSHIFT_YOLO_NIGHTSHIFT_VERSION}"
assert_contains "${build_log}" "--build-arg CODEX_VERSION=${NIGHTSHIFT_YOLO_CODEX_VERSION}"
assert_contains "${build_log}" "--build-arg COPILOT_VERSION=${NIGHTSHIFT_YOLO_COPILOT_VERSION}"
assert_not_contains "${build_log}" '@latest'
