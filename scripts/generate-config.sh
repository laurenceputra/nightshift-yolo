#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
BASE_CONFIG="${REPO_DIR}/config/nightshift.base.yaml"

WORKSPACE=""
OUTPUT=""
PROJECTS_OUTPUT=""
DAYS=45
REQUESTED_CODEX=0
REQUESTED_COPILOT=0
PROVIDER_FILTER=0

usage() {
  cat <<'EOF'
Usage: generate-config.sh --workspace PATH --output FILE [--projects-output FILE] [--days N] [--codex] [--copilot]
EOF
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

WORKSPACE="$(cd "${WORKSPACE}" && pwd)"
mkdir -p "$(dirname "${OUTPUT}")"
if [[ -n "${PROJECTS_OUTPUT}" ]]; then
  mkdir -p "$(dirname "${PROJECTS_OUTPUT}")"
fi

tmp_projects="$(mktemp)"
trap 'rm -f "${tmp_projects}"' EXIT

cutoff_epoch="$(node -e "const days=Number(process.argv[1]); process.stdout.write(String(Math.floor((Date.now() - days*24*60*60*1000)/1000)));" "${DAYS}")"

for candidate in "${WORKSPACE}"/*; do
  [[ -d "${candidate}" ]] || continue
  [[ -d "${candidate}/.git" ]] || continue
  [[ "$(basename "${candidate}")" == "nightshift-yolo" ]] && continue

  if ! last_epoch="$(git -C "${candidate}" log -1 --format=%ct 2>/dev/null)"; then
    continue
  fi

  if [[ -z "${last_epoch}" ]]; then
    continue
  fi

  if (( last_epoch >= cutoff_epoch )); then
    last_iso="$(git -C "${candidate}" log -1 --format=%cI)"
    printf '%s\t%s\n' "${candidate}" "${last_iso}" >> "${tmp_projects}"
  fi
done

sort -o "${tmp_projects}" "${tmp_projects}"

cat "${BASE_CONFIG}" > "${OUTPUT}"
printf '\nproviders:\n' >> "${OUTPUT}"

if [[ "${PROVIDER_FILTER}" == "0" ]]; then
  REQUESTED_CODEX=1
  REQUESTED_COPILOT=1
fi

printf '  preference:\n' >> "${OUTPUT}"
if [[ "${REQUESTED_CODEX}" == "1" ]]; then
  printf '    - codex\n' >> "${OUTPUT}"
fi
if [[ "${REQUESTED_COPILOT}" == "1" ]]; then
  printf '    - copilot\n' >> "${OUTPUT}"
fi

if [[ "${REQUESTED_CODEX}" == "1" ]]; then
  cat >> "${OUTPUT}" <<'EOF'
  codex:
    enabled: true
    data_path: "~/.codex"
    dangerously_bypass_approvals_and_sandbox: true
EOF
fi

if [[ "${REQUESTED_COPILOT}" == "1" ]]; then
  cat >> "${OUTPUT}" <<'EOF'
  copilot:
    enabled: true
    data_path: "~/.copilot"
    dangerously_skip_permissions: true
EOF
fi

if [[ -s "${tmp_projects}" ]]; then
  printf '\nprojects:\n' >> "${OUTPUT}"
  while IFS=$'\t' read -r project_path project_date; do
    printf '  - path: %s\n' "${project_path}" >> "${OUTPUT}"
  done < "${tmp_projects}"
else
  printf '\nprojects: []\n' >> "${OUTPUT}"
fi

if [[ -n "${PROJECTS_OUTPUT}" ]]; then
  cp "${tmp_projects}" "${PROJECTS_OUTPUT}"
fi
