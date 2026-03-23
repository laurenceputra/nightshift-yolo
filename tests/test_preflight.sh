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
make_repo "${WORKDIR}/active" "$(recent_iso 4)"

cat > "${FAKE_BIN}/docker" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
state="${DOCKER_STUB_STATE:?}"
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
      case "${2:-}" in
        '{{.Id}}')
          printf 'sha256:preflight-image\n'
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
      esac
      exit 0
    fi
    printf '[]\n'
    exit 0
    ;;
  build)
    touch "${image_file}"
    exit 0
    ;;
  container)
    exit 1
    ;;
  run)
    printf 'nightshift dry run ok\n'
    exit 0
    ;;
  logs)
    exit 0
    ;;
esac
exit 0
EOF

cat > "${FAKE_BIN}/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == 'auth' && "${2:-}" == 'status' ]]; then
  if [[ "${GH_AUTH_OK:-1}" == '1' ]]; then
    exit 0
  fi
  exit 1
fi
exit 0
EOF

chmod +x "${FAKE_BIN}/docker" "${FAKE_BIN}/gh"

success_output="$(GH_AUTH_OK=1 "${ROOT}/bin/nightshift-yolo" preflight --workspace "${WORKDIR}" --copilot)"
assert_contains "${success_output}" 'Preflight status: PASS (with warnings)'
assert_contains "${success_output}" 'PASS Docker CLI'
assert_contains "${success_output}" 'PASS Docker daemon'
assert_contains "${success_output}" 'PASS Copilot auth files'
assert_contains "${success_output}" 'PASS GitHub auth'
assert_contains "${success_output}" 'PASS Nightshift dry-run'
assert_contains "${success_output}" 'WARN SSH auth'

make_repo "${WORKDIR}/ssh-container" "$(recent_iso 1)"
git -C "${WORKDIR}/ssh-container" remote add origin git@github.com:example/ssh-container.git
mkdir -p "${HOME}/.ssh"
printf 'fake-private-key\n' > "${HOME}/.ssh/id_ed25519"

container_ssh_output="$("${ROOT}/bin/nightshift-yolo" preflight --workspace "${WORKDIR}" --codex --include ssh-container)"
assert_contains "${container_ssh_output}" 'Preflight status: PASS'
assert_contains "${container_ssh_output}" 'PASS SSH auth'

rm -rf "${HOME}/.copilot"

set +e
failure_output="$(GH_AUTH_OK=0 "${ROOT}/bin/nightshift-yolo" preflight --workspace "${WORKDIR}" --copilot 2>&1)"
failure_status=$?
set -e

if [[ "${failure_status}" == '0' ]]; then
  echo 'Expected preflight failure when Copilot prerequisites are missing.' >&2
  exit 1
fi
assert_contains "${failure_output}" 'Preflight status: FAIL'
assert_contains "${failure_output}" 'missing ~/.copilot auth material'
assert_contains "${failure_output}" 'GitHub CLI auth is required when Copilot is enabled'
