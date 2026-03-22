#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Expected commit summary format:
  type(scope): subject
  type: subject

Allowed types:
  build, chore, ci, docs, feat, fix, perf, refactor, style, test

Allowed exceptions:
  Merge ...
  Revert ...
  fixup! ...
  squash! ...

Examples:
  feat(cli): add commit hook installer
  docs: explain local hook setup
EOF
}

fail() {
  local reason="$1"
  printf 'Invalid commit message: %s\n\n' "${reason}" >&2
  usage
  exit 1
}

trim_whitespace() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "${value}"
}

if [[ $# -ne 1 ]]; then
  printf 'Usage: %s <commit-message-file>\n' "${0##*/}" >&2
  exit 1
fi

message_file="$1"

if [[ ! -f "${message_file}" ]]; then
  printf 'Commit message file not found: %s\n' "${message_file}" >&2
  exit 1
fi

summary_line="$(
  awk '
    /^[[:space:]]*#/ { next }
    /^[[:space:]]*$/ { next }
    { print; exit }
  ' "${message_file}"
)"

if [[ -z "${summary_line}" ]]; then
  fail "commit summary is empty"
fi

exception_subject=""
matched_exception=0

if [[ "${summary_line}" =~ ^(Merge|Revert)[[:space:]]+(.*)$ ]]; then
  exception_subject="${BASH_REMATCH[2]}"
  matched_exception=1
elif [[ "${summary_line}" =~ ^(fixup|squash)\![[:space:]]+(.*)$ ]]; then
  exception_subject="${BASH_REMATCH[2]}"
  matched_exception=1
fi

if (( matched_exception )); then
  if [[ -z "$(trim_whitespace "${exception_subject}")" ]]; then
    fail "exception commits must include non-whitespace text after the prefix"
  fi
  exit 0
fi

allowed_types='build|chore|ci|docs|feat|fix|perf|refactor|style|test'

if ! [[ "${summary_line}" =~ ^(${allowed_types})(\([a-z0-9][a-z0-9._/-]*\))?(!)?:\ .+ ]]; then
  fail "use type(scope): subject with a supported lowercase type"
fi

subject="${summary_line#*: }"
trimmed_subject="$(trim_whitespace "${subject}")"
subject_length="${#trimmed_subject}"
normalized_subject="$(printf '%s' "${trimmed_subject}" | tr '[:upper:]' '[:lower:]')"

if [[ -z "${trimmed_subject}" ]]; then
  fail "subject must include non-whitespace text"
fi

if (( subject_length < 5 )); then
  fail "subject must be at least 5 characters"
fi

if (( subject_length > 72 )); then
  fail "subject must be 72 characters or fewer"
fi

if [[ "${trimmed_subject}" == *. ]]; then
  fail "subject should not end with a period"
fi

case "${normalized_subject}" in
  wip|update|updates|misc|changes|change|temp|minor\ fixes|stuff|things|update\ stuff)
    fail "subject is too vague; describe the change"
    ;;
esac
