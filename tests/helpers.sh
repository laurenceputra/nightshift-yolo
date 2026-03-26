#!/usr/bin/env bash

reset_launcher_test_env() {
  local vars=(
    NIGHTSHIFT_YOLO_IMAGE
    NIGHTSHIFT_YOLO_DAYS
    NIGHTSHIFT_YOLO_INTERVAL_SECONDS
    NIGHTSHIFT_YOLO_MAX_TASKS
    NIGHTSHIFT_YOLO_MAX_PROJECTS
    NIGHTSHIFT_YOLO_MAX_PERCENT
    NIGHTSHIFT_YOLO_RESERVE_PERCENT
    NIGHTSHIFT_YOLO_BILLING_MODE
    NIGHTSHIFT_YOLO_SNAPSHOT_INTERVAL
    NIGHTSHIFT_YOLO_WEEKLY_TOKENS
    NIGHTSHIFT_YOLO_COPILOT_MONTHLY_REQUESTS
    NIGHTSHIFT_YOLO_PROJECTS_FILE
    NIGHTSHIFT_YOLO_CONFIG_FILE
    NIGHTSHIFT_YOLO_CALIBRATE_ENABLED
    NIGHTSHIFT_YOLO_IGNORE_BUDGET
    NIGHTSHIFT_YOLO_INCLUDE
    NIGHTSHIFT_YOLO_EXCLUDE
    NIGHTSHIFT_YOLO_INSTALL_DIR
    NIGHTSHIFT_YOLO_BIN_DIR
    NIGHTSHIFT_YOLO_RUN_ONCE
    NIGHTSHIFT_YOLO_ENABLED_PROVIDERS
  )

  unset "${vars[@]}"
}

reset_launcher_test_env

: "${NIGHTSHIFT_YOLO_NIGHTSHIFT_VERSION:=v9.9.9}"
: "${NIGHTSHIFT_YOLO_CODEX_VERSION:=9.9.8}"
: "${NIGHTSHIFT_YOLO_COPILOT_VERSION:=9.9.7}"

export NIGHTSHIFT_YOLO_NIGHTSHIFT_VERSION
export NIGHTSHIFT_YOLO_CODEX_VERSION
export NIGHTSHIFT_YOLO_COPILOT_VERSION

TEST_CLEANUP_PATHS=()

setup_docker_test_env() {
  WORKDIR="$(mktemp -d)"
  TEST_HOME="$(mktemp -d)"
  FAKE_BIN="$(mktemp -d)"
  DOCKER_STATE="$(mktemp -d)"
  TEST_CLEANUP_PATHS=("${WORKDIR}" "${TEST_HOME}" "${FAKE_BIN}" "${DOCKER_STATE}")

  export WORKDIR
  export TEST_HOME
  export FAKE_BIN
  export DOCKER_STATE
  export HOME="${TEST_HOME}"
  export XDG_STATE_HOME="${WORKDIR}/state"
  export PATH="${FAKE_BIN}:${PATH}"
  export DOCKER_STUB_STATE="${DOCKER_STATE}"

  trap cleanup_test_env EXIT
}

cleanup_test_env() {
  local path
  for path in "${TEST_CLEANUP_PATHS[@]}"; do
    rm -rf "${path}"
  done
}

add_test_cleanup_path() {
  TEST_CLEANUP_PATHS+=("$1")
}

make_test_home_dirs() {
  local path
  for path in "$@"; do
    mkdir -p "${HOME}/${path}"
  done
}

write_fake_gh_auth_stub() {
  local mode="$1"

  cat > "${FAKE_BIN}/gh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
auth_mode='${mode}'
if [[ "\${1:-}" == 'auth' && "\${2:-}" == 'status' ]]; then
  case "\${auth_mode}" in
    always-pass)
      exit 0
      ;;
    always-fail)
      exit 1
      ;;
    env-toggle)
      if [[ "\${GH_AUTH_OK:-1}" == '1' ]]; then
        exit 0
      fi
      exit 1
      ;;
  esac
fi
exit 0
EOF

  chmod +x "${FAKE_BIN}/gh"
}

recent_iso() {
  node -e 'const days=Number(process.argv[1]); const d=new Date(Date.now()-days*24*60*60*1000); process.stdout.write(d.toISOString());' "$1"
}

make_repo() {
  local path="$1"
  local when="$2"
  mkdir -p "${path}"
  git init -q "${path}"
  git -C "${path}" config user.name "test"
  git -C "${path}" config user.email "test@example.com"
  printf '%s\n' "${path}" > "${path}/README.md"
  git -C "${path}" add README.md
  GIT_AUTHOR_DATE="${when}" GIT_COMMITTER_DATE="${when}" git -C "${path}" commit -q -m "init"
}

assert_contains() {
  local haystack="$1"
  local needle="$2"
  if [[ "${haystack}" != *"${needle}"* ]]; then
    printf 'Expected output to contain: %s\n' "${needle}" >&2
    exit 1
  fi
}

assert_not_contains() {
  local haystack="$1"
  local needle="$2"
  if [[ "${haystack}" == *"${needle}"* ]]; then
    printf 'Did not expect output to contain: %s\n' "${needle}" >&2
    exit 1
  fi
}
