#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
WORKSPACE="$(pwd)"

declare -a FINDING_SEVERITIES=()
declare -a FINDING_TITLES=()
declare -a FINDING_SOURCES=()
declare -a FINDING_EVIDENCE=()
declare -a FINDING_RATIONALES=()

fatal() {
  printf '%s\n' "$1" >&2
  exit 1
}

require_arg() {
  local flag="$1"
  local value="${2:-}"
  if [[ -z "${value}" ]]; then
    fatal "Missing value for ${flag}"
  fi
}

resolve_dir() {
  local path="$1"
  [[ -d "${path}" ]] || fatal "Directory does not exist: ${path}"
  (cd "${path}" && pwd -P)
}

trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "${value}"
}

join_by() {
  local separator="$1"
  shift || true
  local first=1 item
  for item in "$@"; do
    if [[ "${first}" == "1" ]]; then
      printf '%s' "${item}"
      first=0
    else
      printf '%s%s' "${separator}" "${item}"
    fi
  done
}

add_finding() {
  FINDING_SEVERITIES+=("$1")
  FINDING_TITLES+=("$2")
  FINDING_SOURCES+=("$3")
  FINDING_EVIDENCE+=("$4")
  FINDING_RATIONALES+=("$5")
}

append_apt_tokens() {
  local text="$1"
  local -n target_ref="$2"
  local token
  text="${text//\\/ }"
  for token in ${text}; do
    case "${token}" in
      apt-get|install|-y|--no-install-recommends|'')
        ;;
      '&&')
        return 1
        ;;
      *)
        target_ref+=("${token}")
        ;;
    esac
  done
  return 0
}

scan_docker_base_images() {
  local dockerfile="$1"
  local line line_no=0 trimmed image_ref
  while IFS= read -r line || [[ -n "${line}" ]]; do
    line_no=$((line_no + 1))
    trimmed="$(trim "${line}")"
    if [[ "${trimmed}" =~ ^FROM[[:space:]]+([^[:space:]]+) ]]; then
      image_ref="${BASH_REMATCH[1]}"
      if [[ "${image_ref}" != *@sha256:* ]]; then
        add_finding \
          "HIGH" \
          "Floating Docker base image tag" \
          "Dockerfile:${line_no}" \
          "${trimmed}" \
          "The Docker build depends on a mutable upstream tag instead of an immutable digest, so rebuilds can pick up different base contents without a repository change."
      fi
    fi
  done < "${dockerfile}"
}

scan_unpinned_apt_packages() {
  local dockerfile="$1"
  local line line_no=0 capture=0 range_start=0 range_end=0 trimmed
  local -a packages=()

  while IFS= read -r line || [[ -n "${line}" ]]; do
    line_no=$((line_no + 1))
    if [[ "${capture}" == "0" && "${line}" == *'apt-get install'* ]]; then
      capture=1
      range_start="${line_no}"
      if ! append_apt_tokens "${line#*apt-get install}" packages; then
        range_end="${line_no}"
        break
      fi
      continue
    fi

    if [[ "${capture}" == "1" ]]; then
      trimmed="$(trim "${line}")"
      if [[ "${trimmed}" == '&& rm -rf'* ]]; then
        break
      fi
      if ! append_apt_tokens "${line}" packages; then
        range_end="${line_no}"
        break
      fi
      range_end="${line_no}"
    fi
  done < "${dockerfile}"

  if [[ "${#packages[@]}" -gt 0 ]]; then
    add_finding \
      "MEDIUM" \
      "Unpinned apt-get install packages" \
      "Dockerfile:${range_start}-${range_end}" \
      "$(join_by ', ' "${packages[@]}")" \
      "The image build lets apt resolve whatever package versions are current for the base image at build time, which reduces reproducibility and can introduce unexpected regressions."
  fi
}

scan_runtime_version_resolution() {
  local launcher="$1"
  if grep -Fq 'releases/latest' "${launcher}" && grep -Fq 'registry.npmjs.org/${encoded_name}/latest' "${launcher}"; then
    add_finding \
      "MEDIUM" \
      "Runtime resolves latest upstream tool versions" \
      "bin/nightshift-yolo (resolve_latest_nightshift_version, resolve_latest_npm_package_version, resolve_requested_tool_versions)" \
      "Nightshift defaults to GitHub releases/latest, and Codex/Copilot default to npm /latest unless NIGHTSHIFT_YOLO_* overrides are set." \
      "Repeated preflight, start, or version runs can select different Nightshift, Codex, or Copilot versions over time without a repository diff."
  fi
}

scan_build_pull_behavior() {
  local launcher="$1"
  if grep -Fq 'docker build \' "${launcher}" && grep -Fq '    --pull \' "${launcher}"; then
    add_finding \
      "MEDIUM" \
      "Docker builds always refresh upstream layers" \
      "bin/nightshift-yolo (build_image)" \
      "docker build --pull is always used when the image is refreshed." \
      "Refreshing tags and base layers at build time keeps images current, but it also increases supply-chain drift when upstream inputs are not pinned to immutable digests."
  fi
}

scan_host_node_dependency() {
  local launcher="$1"
  if grep -Fq 'node -e' "${launcher}"; then
    add_finding \
      "LOW" \
      "Host launcher depends on Node.js" \
      "bin/nightshift-yolo (realpath_existing, fetch_json_field, resolve_latest_npm_package_version)" \
      "The launcher shells out to node -e for path resolution, URL encoding, and JSON HTTP parsing on the host." \
      "Nightshift itself runs in Docker, but launcher correctness still depends on a compatible host Node.js installation and runtime behavior."
  fi
}

print_report() {
  local total="${#FINDING_TITLES[@]}"
  local high=0 medium=0 low=0
  local index severity

  for severity in "${FINDING_SEVERITIES[@]}"; do
    case "${severity}" in
      HIGH) high=$((high + 1)) ;;
      MEDIUM) medium=$((medium + 1)) ;;
      LOW) low=$((low + 1)) ;;
    esac
  done

  printf 'Dependency risk scan: static/offline heuristics\n'
  printf 'Workspace root: %s\n' "${WORKSPACE}"
  printf 'Runtime root: %s\n' "${REPO_DIR}"
  printf 'Scope: Docker build inputs, runtime version-resolution behavior, and host-side launcher assumptions derived from local files only.\n'
  printf 'Not checked: live vulnerability feeds, transitive dependency graphs, package signatures, or external advisory services.\n'
  printf '\n'

  if [[ "${total}" == "0" ]]; then
    printf 'No findings detected by the current heuristic set.\n'
  else
    printf 'Findings:\n'
    for index in "${!FINDING_TITLES[@]}"; do
      printf '%s. [%s] %s\n' \
        "$((index + 1))" \
        "${FINDING_SEVERITIES[${index}]}" \
        "${FINDING_TITLES[${index}]}"
      printf '   Source: %s\n' "${FINDING_SOURCES[${index}]}"
      printf '   Evidence: %s\n' "${FINDING_EVIDENCE[${index}]}"
      printf '   Rationale: %s\n' "${FINDING_RATIONALES[${index}]}"
    done
  fi

  printf '\nSummary: %s finding(s) — %s high, %s medium, %s low.\n' "${total}" "${high}" "${medium}" "${low}"
}

while [[ "${#}" -gt 0 ]]; do
  case "${1}" in
    --repo-dir)
      require_arg '--repo-dir' "${2:-}"
      REPO_DIR="${2}"
      shift 2
      ;;
    --workspace)
      require_arg '--workspace' "${2:-}"
      WORKSPACE="${2}"
      shift 2
      ;;
    --help|-h)
      cat <<'EOF'
Usage:
  scan-dependency-risks.sh [--repo-dir PATH] [--workspace PATH]
EOF
      exit 0
      ;;
    *)
      fatal "Unknown argument: ${1}"
      ;;
  esac
done

REPO_DIR="$(resolve_dir "${REPO_DIR}")"
WORKSPACE="$(resolve_dir "${WORKSPACE}")"

launcher="${REPO_DIR}/bin/nightshift-yolo"
dockerfile="${REPO_DIR}/Dockerfile"

[[ -f "${launcher}" ]] || fatal "Missing launcher file: ${launcher}"
[[ -f "${dockerfile}" ]] || fatal "Missing Dockerfile: ${dockerfile}"

scan_docker_base_images "${dockerfile}"
scan_unpinned_apt_packages "${dockerfile}"
scan_runtime_version_resolution "${launcher}"
scan_build_pull_behavior "${launcher}"
scan_host_node_dependency "${launcher}"
print_report
