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
container_file="${state}/container-status"

case "${1:-}" in
  info)
    exit 0
    ;;
  image)
    shift
    if [[ "${1:-}" == 'inspect' ]]; then
      if [[ "${2:-}" == '--format' ]]; then
        printf 'sha256:start-fail\n'
      else
        printf '[]\n'
      fi
      exit 0
    fi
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
    if [[ "$*" == *'nightshift run --dry-run --yes --max-projects 1 --max-tasks 1'* ]]; then
      printf 'nightshift dry run ok\n'
      exit 0
    fi
    printf 'exited\n' > "${container_file}"
    exit 0
    ;;
  rm)
    rm -f "${container_file}"
    exit 0
    ;;
  logs)
    printf 'boom\n'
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

set +e
failure_output="$("${ROOT}/bin/nightshift-yolo" start --workspace "${WORKDIR}" --codex 2>&1)"
failure_status=$?
set -e

if [[ "${failure_status}" == '0' ]]; then
  echo 'Expected start to fail when the container exits immediately.' >&2
  exit 1
fi

assert_contains "${failure_output}" 'Container exited immediately'
assert_contains "${failure_output}" 'Recent logs:'
assert_contains "${failure_output}" 'boom'
