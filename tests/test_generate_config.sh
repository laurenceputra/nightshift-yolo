#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT}/tests/helpers.sh"

WORKDIR="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}"' EXIT

make_repo "${WORKDIR}/active-a" "$(recent_iso 10)"
make_repo "${WORKDIR}/active-b" "$(recent_iso 20)"
make_repo "${WORKDIR}/stale" "$(recent_iso 90)"
mkdir -p "${WORKDIR}/active-a/subdir" "${WORKDIR}/active-b/subdir"

OUT="${WORKDIR}/config.yaml"
PROJECTS="${WORKDIR}/projects.txt"
SUMMARY="${WORKDIR}/summary.env"

"${ROOT}/scripts/generate-config.sh" \
  --workspace "${WORKDIR}" \
  --days 45 \
  --output "${OUT}" \
  --projects-output "${PROJECTS}" \
  --summary-output "${SUMMARY}"

default_config="$(<"${OUT}")"
default_projects="$(<"${PROJECTS}")"
default_summary="$(<"${SUMMARY}")"

assert_contains "${default_config}" 'max_percent: 80'
assert_contains "${default_config}" 'reserve_percent: 20'
assert_contains "${default_config}" 'billing_mode: subscription'
assert_contains "${default_config}" 'calibrate_enabled: true'
assert_contains "${default_config}" 'snapshot_interval: 30m'
assert_contains "${default_config}" '    - codex'
assert_contains "${default_config}" '    - copilot'
assert_contains "${default_config}" '  claude:'
assert_contains "${default_config}" '    enabled: false'
assert_contains "${default_config}" "  - path: '/workspace/active-a'"
assert_contains "${default_config}" "  - path: '/workspace/active-b'"
assert_contains "${default_projects}" 'active-a'
assert_contains "${default_projects}" 'active-b'
assert_not_contains "${default_projects}" 'stale'
assert_contains "${default_summary}" 'event_name=config.generated'
assert_contains "${default_summary}" 'event_status=ready'
assert_contains "${default_summary}" "runtime_workspace=${WORKDIR}"
assert_contains "${default_summary}" 'provider_enabled=codex,copilot'
assert_contains "${default_summary}" 'provider_preference=codex,copilot'
assert_contains "${default_summary}" 'project_count=2'
assert_contains "${default_summary}" 'project_path=active-a'
assert_contains "${default_summary}" 'project_path=active-b'

copilot_budget_out="${WORKDIR}/copilot-budget.yaml"
copilot_budget_summary="${WORKDIR}/copilot-budget-summary.env"
"${ROOT}/scripts/generate-config.sh" \
  --workspace "${WORKDIR}" \
  --days 45 \
  --output "${copilot_budget_out}" \
  --summary-output "${copilot_budget_summary}" \
  --copilot \
  --weekly-tokens 900000 \
  --copilot-monthly-requests 1200

copilot_budget_config="$(<"${copilot_budget_out}")"
copilot_budget_summary_data="$(<"${copilot_budget_summary}")"
assert_contains "${copilot_budget_config}" 'weekly_tokens: 900000'
assert_contains "${copilot_budget_config}" $'  per_provider:\n    copilot: 300'
assert_contains "${copilot_budget_summary_data}" 'budget_weekly_tokens=900000'
assert_contains "${copilot_budget_summary_data}" 'budget_copilot_monthly_requests=1200'
assert_contains "${copilot_budget_summary_data}" 'budget_copilot_weekly_budget=300'

manifest="${WORKDIR}/projects.txt.manifest"
cat > "${manifest}" <<EOF
# curated projects
active-b/subdir

EOF

filtered_out="${WORKDIR}/filtered.yaml"
filtered_projects="${WORKDIR}/filtered-projects.txt"
"${ROOT}/scripts/generate-config.sh" \
  --workspace "${WORKDIR}" \
  --days 45 \
  --output "${filtered_out}" \
  --projects-output "${filtered_projects}" \
  --projects-file "${manifest}" \
  --include active-a/subdir \
  --exclude active-b \
  --copilot

filtered_config="$(<"${filtered_out}")"
filtered_list="$(<"${filtered_projects}")"
assert_contains "${filtered_config}" 'data_path: "~/.copilot"'
assert_not_contains "${filtered_config}" 'data_path: "~/.codex"'
assert_contains "${filtered_config}" $'  codex:\n    enabled: false'
assert_contains "${filtered_config}" "  - path: '/workspace/active-a'"
assert_contains "${filtered_list}" 'active-a'
assert_not_contains "${filtered_list}" 'active-b'

set +e
invalid_output="$("${ROOT}/scripts/generate-config.sh" --workspace "${WORKDIR}" --output "${WORKDIR}/invalid.yaml" --max-percent 90 --reserve-percent 20 2>&1)"
invalid_status=$?
set -e

if [[ "${invalid_status}" == "0" ]]; then
  echo 'Expected invalid budget settings to fail.' >&2
  exit 1
fi
assert_contains "${invalid_output}" 'must not exceed 100'
