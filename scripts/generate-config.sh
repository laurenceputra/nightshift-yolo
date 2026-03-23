#!/usr/bin/env bash
set -euo pipefail

WORKSPACE=""
OUTPUT=""
PROJECTS_OUTPUT=""
SUMMARY_OUTPUT=""
PROJECTS_FILE=""

DAYS=45
REQUESTED_CODEX=0
REQUESTED_COPILOT=0
PROVIDER_FILTER=0

MAX_PERCENT=80
RESERVE_PERCENT=20
BILLING_MODE="subscription"
CALIBRATE_ENABLED="true"
SNAPSHOT_INTERVAL="30m"
WEEKLY_TOKENS=""
COPILOT_MONTHLY_REQUESTS=""
COPILOT_WEEKLY_BUDGET=""

declare -a INCLUDE_PATHS=()
declare -a EXCLUDE_PATHS=()

usage() {
  cat <<'EOF'
Usage: generate-config.sh --workspace PATH --output FILE [options]

Options:
  --projects-output FILE
  --summary-output FILE
  --days N
  --codex
  --copilot
  --max-percent N
  --reserve-percent N
  --billing-mode MODE
  --calibrate
  --no-calibrate
  --snapshot-interval DURATION
  --weekly-tokens N
  --copilot-monthly-requests N
  --include PATH
  --exclude PATH
  --projects-file PATH
EOF
}

is_integer() {
  [[ "$1" =~ ^[0-9]+$ ]]
}

lower() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

yaml_quote() {
  local value="$1"
  value=${value//\'/\'\'}
  printf "'%s'" "${value}"
}

realpath_existing() {
  node -e 'const fs=require("fs"); process.stdout.write(fs.realpathSync.native(process.argv[1]));' "$1"
}

resolve_path_noexist() {
  node -e 'const path=require("path"); process.stdout.write(path.resolve(process.argv[1]));' "$1"
}

is_within_workspace() {
  local candidate="$1"
  [[ "${candidate}" == "${WORKSPACE}" || "${candidate}" == "${WORKSPACE}/"* ]]
}

workspace_relative() {
  local path="$1"
  if [[ "${path}" == "${WORKSPACE}" ]]; then
    printf '.'
  else
    printf '%s' "${path#"${WORKSPACE}/"}"
  fi
}

container_project_path() {
  local absolute_path="$1"
  local relative_path
  relative_path="$(workspace_relative "${absolute_path}")"
  if [[ "${relative_path}" == "." ]]; then
    printf '/workspace\n'
  else
    printf '/workspace/%s\n' "${relative_path}"
  fi
}

resolve_repo_root() {
  local candidate="$1"
  if [[ ! -e "${candidate}" ]]; then
    return 1
  fi
  if [[ ! -d "${candidate}" ]]; then
    candidate="$(dirname "${candidate}")"
  fi

  local repo_root
  if ! repo_root="$(git -C "${candidate}" rev-parse --show-toplevel 2>/dev/null)"; then
    return 1
  fi
  repo_root="$(realpath_existing "${repo_root}")"
  if ! is_within_workspace "${repo_root}"; then
    return 1
  fi

  printf '%s\n' "${repo_root}"
}

add_unique() {
  local value="$1"
  shift
  local existing
  for existing in "$@"; do
    if [[ "${existing}" == "${value}" ]]; then
      return 0
    fi
  done
  return 1
}

validate_duration() {
  [[ "$1" =~ ^([0-9]+(ns|us|ms|s|m|h))+$ ]]
}

append_line() {
  local file="$1"
  local line="$2"
  printf '%s\n' "${line}" >> "${file}"
}

while [[ "${#}" -gt 0 ]]; do
  case "${1}" in
    --workspace)
      WORKSPACE="${2}"
      shift 2
      ;;
    --output)
      OUTPUT="${2}"
      shift 2
      ;;
    --projects-output)
      PROJECTS_OUTPUT="${2}"
      shift 2
      ;;
    --summary-output)
      SUMMARY_OUTPUT="${2}"
      shift 2
      ;;
    --days)
      DAYS="${2}"
      shift 2
      ;;
    --codex)
      REQUESTED_CODEX=1
      PROVIDER_FILTER=1
      shift
      ;;
    --copilot)
      REQUESTED_COPILOT=1
      PROVIDER_FILTER=1
      shift
      ;;
    --max-percent)
      MAX_PERCENT="${2}"
      shift 2
      ;;
    --reserve-percent)
      RESERVE_PERCENT="${2}"
      shift 2
      ;;
    --billing-mode)
      BILLING_MODE="${2}"
      shift 2
      ;;
    --calibrate)
      CALIBRATE_ENABLED="true"
      shift
      ;;
    --no-calibrate)
      CALIBRATE_ENABLED="false"
      shift
      ;;
    --snapshot-interval)
      SNAPSHOT_INTERVAL="${2}"
      shift 2
      ;;
    --weekly-tokens)
      WEEKLY_TOKENS="${2}"
      shift 2
      ;;
    --copilot-monthly-requests)
      COPILOT_MONTHLY_REQUESTS="${2}"
      shift 2
      ;;
    --include)
      INCLUDE_PATHS+=("${2}")
      shift 2
      ;;
    --exclude)
      EXCLUDE_PATHS+=("${2}")
      shift 2
      ;;
    --projects-file)
      PROJECTS_FILE="${2}"
      shift 2
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: ${1}" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ -z "${WORKSPACE}" || -z "${OUTPUT}" ]]; then
  usage >&2
  exit 1
fi

WORKSPACE="$(realpath_existing "${WORKSPACE}")"

if ! is_integer "${DAYS}"; then
  echo "Invalid --days value: ${DAYS}" >&2
  exit 1
fi

if ! is_integer "${MAX_PERCENT}" || (( MAX_PERCENT < 0 || MAX_PERCENT > 100 )); then
  echo "Invalid --max-percent value: ${MAX_PERCENT}" >&2
  exit 1
fi

if ! is_integer "${RESERVE_PERCENT}" || (( RESERVE_PERCENT < 0 || RESERVE_PERCENT > 100 )); then
  echo "Invalid --reserve-percent value: ${RESERVE_PERCENT}" >&2
  exit 1
fi

if (( MAX_PERCENT + RESERVE_PERCENT > 100 )); then
  echo "Invalid budget settings: --max-percent + --reserve-percent must not exceed 100" >&2
  exit 1
fi

BILLING_MODE="$(lower "${BILLING_MODE}")"
if [[ "${BILLING_MODE}" != "subscription" && "${BILLING_MODE}" != "api" ]]; then
  echo "Invalid --billing-mode value: ${BILLING_MODE}" >&2
  exit 1
fi

CALIBRATE_ENABLED="$(lower "${CALIBRATE_ENABLED}")"
if [[ "${CALIBRATE_ENABLED}" != "true" && "${CALIBRATE_ENABLED}" != "false" ]]; then
  echo "Invalid calibrate setting: ${CALIBRATE_ENABLED}" >&2
  exit 1
fi

if ! validate_duration "${SNAPSHOT_INTERVAL}"; then
  echo "Invalid --snapshot-interval value: ${SNAPSHOT_INTERVAL}" >&2
  exit 1
fi

if [[ -n "${WEEKLY_TOKENS}" ]]; then
  if ! is_integer "${WEEKLY_TOKENS}" || (( WEEKLY_TOKENS <= 0 )); then
    echo "Invalid --weekly-tokens value: ${WEEKLY_TOKENS}" >&2
    exit 1
  fi
fi

if [[ -n "${COPILOT_MONTHLY_REQUESTS}" ]]; then
  if ! is_integer "${COPILOT_MONTHLY_REQUESTS}" || (( COPILOT_MONTHLY_REQUESTS <= 0 )); then
    echo "Invalid --copilot-monthly-requests value: ${COPILOT_MONTHLY_REQUESTS}" >&2
    exit 1
  fi
  COPILOT_WEEKLY_BUDGET=$(( (COPILOT_MONTHLY_REQUESTS + 3) / 4 ))
fi

if [[ "${PROVIDER_FILTER}" == "0" ]]; then
  REQUESTED_CODEX=1
  REQUESTED_COPILOT=1
fi

mkdir -p "$(dirname "${OUTPUT}")"
if [[ -n "${PROJECTS_OUTPUT}" ]]; then
  mkdir -p "$(dirname "${PROJECTS_OUTPUT}")"
fi
if [[ -n "${SUMMARY_OUTPUT}" ]]; then
  mkdir -p "$(dirname "${SUMMARY_OUTPUT}")"
fi

tmp_base="$(mktemp)"
tmp_includes="$(mktemp)"
tmp_excludes="$(mktemp)"
tmp_projects="$(mktemp)"
trap 'rm -f "${tmp_base}" "${tmp_includes}" "${tmp_excludes}" "${tmp_projects}"' EXIT

if [[ -n "${PROJECTS_FILE}" ]]; then
  if [[ "${PROJECTS_FILE}" == /* ]]; then
    PROJECTS_FILE="$(realpath_existing "${PROJECTS_FILE}")"
  else
    PROJECTS_FILE="$(realpath_existing "$(resolve_path_noexist "${PROJECTS_FILE}")")"
  fi

  line_number=0
  while IFS= read -r line || [[ -n "${line}" ]]; do
    line_number=$((line_number + 1))
    line="${line%$'\r'}"
    if [[ "${line}" =~ ^[[:space:]]*$ ]] || [[ "${line}" =~ ^[[:space:]]*# ]]; then
      continue
    fi
    if [[ "${line}" == /* ]]; then
      echo "Invalid projects file entry on line ${line_number}: entries must be workspace-relative" >&2
      exit 1
    fi
    candidate="${WORKSPACE}/${line}"
    if [[ ! -e "${candidate}" ]]; then
      echo "Invalid projects file entry on line ${line_number}: ${line}" >&2
      exit 1
    fi
    if ! repo_root="$(resolve_repo_root "${candidate}")"; then
      echo "Invalid projects file entry on line ${line_number}: ${line}" >&2
      exit 1
    fi
    append_line "${tmp_base}" "${repo_root}"
  done < "${PROJECTS_FILE}"
else
  cutoff_epoch="$(node -e 'const days=Number(process.argv[1]); process.stdout.write(String(Math.floor((Date.now() - days*24*60*60*1000)/1000)));' "${DAYS}")"
  for candidate in "${WORKSPACE}"/*; do
    [[ -d "${candidate}" ]] || continue
    if ! repo_root="$(resolve_repo_root "${candidate}" 2>/dev/null)"; then
      continue
    fi
    if [[ "${repo_root}" != "$(realpath_existing "${candidate}")" ]]; then
      continue
    fi
    if ! last_epoch="$(git -C "${candidate}" log -1 --format=%ct 2>/dev/null)"; then
      continue
    fi
    if [[ -n "${last_epoch}" ]] && (( last_epoch >= cutoff_epoch )); then
      append_line "${tmp_base}" "${repo_root}"
    fi
  done
fi

for include_path in "${INCLUDE_PATHS[@]}"; do
  if [[ "${include_path}" == /* ]]; then
    candidate="${include_path}"
  else
    candidate="${WORKSPACE}/${include_path}"
  fi
  if [[ ! -e "${candidate}" ]]; then
    echo "Invalid --include path: ${include_path}" >&2
    exit 1
  fi
  candidate="$(realpath_existing "${candidate}")"
  if ! is_within_workspace "${candidate}"; then
    echo "Invalid --include path outside workspace: ${include_path}" >&2
    exit 1
  fi
  if ! repo_root="$(resolve_repo_root "${candidate}")"; then
    echo "Invalid --include path (not a git repo): ${include_path}" >&2
    exit 1
  fi
  append_line "${tmp_includes}" "${repo_root}"
done

sort -u "${tmp_base}" -o "${tmp_base}"
sort -u "${tmp_includes}" -o "${tmp_includes}"
cat "${tmp_base}" "${tmp_includes}" | sort -u > "${tmp_projects}"

for exclude_path in "${EXCLUDE_PATHS[@]}"; do
  if [[ "${exclude_path}" == /* ]]; then
    candidate="$(resolve_path_noexist "${exclude_path}")"
  else
    candidate="$(resolve_path_noexist "${WORKSPACE}/${exclude_path}")"
  fi

  if ! is_within_workspace "${candidate}"; then
    echo "Invalid --exclude path outside workspace: ${exclude_path}" >&2
    exit 1
  fi

  if [[ ! -e "${candidate}" ]]; then
    echo "Warning: exclude path did not match any discovered repo: ${exclude_path}" >&2
    continue
  fi

  candidate="$(realpath_existing "${candidate}")"
  if ! repo_root="$(resolve_repo_root "${candidate}")"; then
    echo "Warning: exclude path did not match any discovered repo: ${exclude_path}" >&2
    continue
  fi

  if ! grep -Fqx "${repo_root}" "${tmp_projects}"; then
    echo "Warning: exclude path did not match any discovered repo: ${exclude_path}" >&2
    continue
  fi

  append_line "${tmp_excludes}" "${repo_root}"
done

if [[ -s "${tmp_excludes}" ]]; then
  sort -u "${tmp_excludes}" -o "${tmp_excludes}"
  grep -Fvx -f "${tmp_excludes}" "${tmp_projects}" > "${tmp_projects}.next" || true
  mv "${tmp_projects}.next" "${tmp_projects}"
fi

sort -u "${tmp_projects}" -o "${tmp_projects}"

cat > "${OUTPUT}" <<EOF
schedule:
  cron: "0 */6 * * *"

budget:
  mode: daily
  max_percent: ${MAX_PERCENT}
  reserve_percent: ${RESERVE_PERCENT}
  billing_mode: ${BILLING_MODE}
  calibrate_enabled: ${CALIBRATE_ENABLED}
  snapshot_interval: ${SNAPSHOT_INTERVAL}
EOF

if [[ -n "${WEEKLY_TOKENS}" ]]; then
  printf '  weekly_tokens: %s\n' "${WEEKLY_TOKENS}" >> "${OUTPUT}"
fi

if [[ -n "${COPILOT_WEEKLY_BUDGET}" ]]; then
  cat >> "${OUTPUT}" <<EOF
  per_provider:
    copilot: ${COPILOT_WEEKLY_BUDGET}
EOF
fi

cat >> "${OUTPUT}" <<'EOF'

tasks:
  disabled:
    - skill-groom

providers:
  preference:
EOF

if [[ "${REQUESTED_CODEX}" == "1" ]]; then
  printf '    - codex\n' >> "${OUTPUT}"
fi
if [[ "${REQUESTED_COPILOT}" == "1" ]]; then
  printf '    - copilot\n' >> "${OUTPUT}"
fi

cat >> "${OUTPUT}" <<'EOF'
  claude:
    enabled: false
EOF

if [[ "${REQUESTED_CODEX}" == "1" ]]; then
  cat >> "${OUTPUT}" <<'EOF'
  codex:
    enabled: true
    data_path: "~/.codex"
    dangerously_bypass_approvals_and_sandbox: true
EOF
else
  cat >> "${OUTPUT}" <<'EOF'
  codex:
    enabled: false
EOF
fi

if [[ "${REQUESTED_COPILOT}" == "1" ]]; then
  cat >> "${OUTPUT}" <<'EOF'
  copilot:
    enabled: true
    data_path: "~/.copilot"
    dangerously_skip_permissions: true
EOF
else
  cat >> "${OUTPUT}" <<'EOF'
  copilot:
    enabled: false
EOF
fi

if [[ -s "${tmp_projects}" ]]; then
  printf '\nprojects:\n' >> "${OUTPUT}"
  while IFS= read -r project_path; do
    printf '  - path: %s\n' "$(yaml_quote "$(container_project_path "${project_path}")")" >> "${OUTPUT}"
  done < "${tmp_projects}"
else
  printf '\nprojects: []\n' >> "${OUTPUT}"
fi

if [[ -n "${PROJECTS_OUTPUT}" ]]; then
  : > "${PROJECTS_OUTPUT}"
  while IFS= read -r project_path; do
    workspace_relative "${project_path}" >> "${PROJECTS_OUTPUT}"
    printf '\n' >> "${PROJECTS_OUTPUT}"
  done < "${tmp_projects}"
fi

if [[ -n "${SUMMARY_OUTPUT}" ]]; then
  : > "${SUMMARY_OUTPUT}"
  enabled_providers_csv=""
  first=1
  if [[ "${REQUESTED_CODEX}" == "1" ]]; then
    enabled_providers_csv='codex'
    first=0
  fi
  if [[ "${REQUESTED_COPILOT}" == "1" ]]; then
    if [[ "${first}" == "0" ]]; then
      enabled_providers_csv+=","
    fi
    enabled_providers_csv+='copilot'
  fi

  declare -a summary_projects=()
  while IFS= read -r project_path; do
    summary_projects+=("$(workspace_relative "${project_path}")")
  done < "${tmp_projects}"

  printf 'event_name=config.generated\n' >> "${SUMMARY_OUTPUT}"
  printf 'event_status=ready\n' >> "${SUMMARY_OUTPUT}"
  printf 'runtime_workspace=%s\n' "${WORKSPACE}" >> "${SUMMARY_OUTPUT}"
  printf 'budget_mode=daily\n' >> "${SUMMARY_OUTPUT}"
  printf 'budget_max_percent=%s\n' "${MAX_PERCENT}" >> "${SUMMARY_OUTPUT}"
  printf 'budget_reserve_percent=%s\n' "${RESERVE_PERCENT}" >> "${SUMMARY_OUTPUT}"
  printf 'budget_billing_mode=%s\n' "${BILLING_MODE}" >> "${SUMMARY_OUTPUT}"
  printf 'budget_calibrate_enabled=%s\n' "${CALIBRATE_ENABLED}" >> "${SUMMARY_OUTPUT}"
  printf 'budget_snapshot_interval=%s\n' "${SNAPSHOT_INTERVAL}" >> "${SUMMARY_OUTPUT}"
  printf 'budget_weekly_tokens=%s\n' "${WEEKLY_TOKENS}" >> "${SUMMARY_OUTPUT}"
  printf 'budget_copilot_monthly_requests=%s\n' "${COPILOT_MONTHLY_REQUESTS}" >> "${SUMMARY_OUTPUT}"
  printf 'budget_copilot_weekly_budget=%s\n' "${COPILOT_WEEKLY_BUDGET}" >> "${SUMMARY_OUTPUT}"
  printf 'provider_enabled=%s\n' "${enabled_providers_csv}" >> "${SUMMARY_OUTPUT}"
  printf 'provider_preference=%s\n' "${enabled_providers_csv}" >> "${SUMMARY_OUTPUT}"
  printf 'project_count=%s\n' "${#summary_projects[@]}" >> "${SUMMARY_OUTPUT}"
  for project_path in "${summary_projects[@]}"; do
    printf 'project_path=%s\n' "${project_path}" >> "${SUMMARY_OUTPUT}"
  done
fi
