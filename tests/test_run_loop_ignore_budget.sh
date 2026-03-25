#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT}/tests/helpers.sh"

TEST_HOME="$(mktemp -d)"
FAKE_BIN="$(mktemp -d)"
trap 'rm -rf "${TEST_HOME}" "${FAKE_BIN}"' EXIT

export HOME="${TEST_HOME}"
export PATH="${FAKE_BIN}:${PATH}"

mkdir -p "${HOME}/.config/nightshift"
cat > "${HOME}/.config/nightshift/config.yaml" <<'EOF'
schedule:
  cron: "0 */6 * * *"
EOF

cat > "${FAKE_BIN}/nightshift" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
log_file="${NIGHTSHIFT_STUB_LOG:?}"
case "${1:-}" in
  doctor)
    exit 0
    ;;
  preview)
    printf 'preview %s\n' "$*" >> "${log_file}"
    exit 0
    ;;
  run)
    printf 'run %s\n' "$*" >> "${log_file}"
    exit 0
    ;;
  *)
    exit 0
    ;;
esac
EOF
chmod +x "${FAKE_BIN}/nightshift"

run_log="${TEST_HOME}/nightshift-run.log"
export NIGHTSHIFT_STUB_LOG="${run_log}"

NIGHTSHIFT_YOLO_RUN_ONCE=1 \
NIGHTSHIFT_YOLO_IGNORE_BUDGET=true \
NIGHTSHIFT_YOLO_MAX_PROJECTS=0 \
NIGHTSHIFT_YOLO_ENABLED_PROVIDERS=copilot \
"${ROOT}/docker/run-loop.sh" >/dev/null

copilot_run="$(<"${run_log}")"
assert_contains "${copilot_run}" '--ignore-budget'
assert_contains "${copilot_run}" 'preview preview --plain --explain --ignore-budget'
assert_contains "${copilot_run}" 'run run --yes --max-tasks 1 --ignore-budget'

: > "${run_log}"
NIGHTSHIFT_YOLO_RUN_ONCE=1 \
NIGHTSHIFT_YOLO_IGNORE_BUDGET=true \
NIGHTSHIFT_YOLO_MAX_PROJECTS=0 \
NIGHTSHIFT_YOLO_ENABLED_PROVIDERS=codex,copilot \
"${ROOT}/docker/run-loop.sh" >/dev/null

mixed_run="$(<"${run_log}")"
assert_not_contains "${mixed_run}" '--ignore-budget'
assert_contains "${mixed_run}" 'preview preview --plain --explain'
assert_contains "${mixed_run}" 'run run --yes --max-tasks 1'
