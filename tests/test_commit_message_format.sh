#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT}/tests/helpers.sh"

TMPDIR="$(mktemp -d)"
trap 'rm -rf "${TMPDIR}"' EXIT

VALIDATOR="${ROOT}/scripts/validate-commit-message.sh"

assert_valid() {
  local name="$1"
  local message="$2"
  local file="${TMPDIR}/${name}.txt"

  printf '%s\n' "${message}" > "${file}"
  "${VALIDATOR}" "${file}"
}

assert_invalid() {
  local name="$1"
  local message="$2"
  local expected="$3"
  local file="${TMPDIR}/${name}.txt"
  local output_file="${TMPDIR}/${name}.out"

  printf '%s\n' "${message}" > "${file}"

  if "${VALIDATOR}" "${file}" >"${output_file}" 2>&1; then
    printf 'Expected validator to reject %s\n' "${name}" >&2
    exit 1
  fi

  assert_contains "$(<"${output_file}")" "${expected}"
}

assert_valid "with-scope" "feat(cli): add commit hook installer"
assert_valid "without-scope" "docs: explain local hook setup"
assert_valid "breaking-change" "refactor(config)!: drop legacy config format"
assert_valid "merge-exception" "Merge branch 'main' into feat/commit-message-normalizer"
assert_valid "revert-exception" "Revert \"feat(cli): add commit hook installer\""
assert_valid "fixup-exception" "fixup! feat(cli): add commit hook installer"
assert_valid "squash-exception" "squash! docs: explain local hook setup"
assert_valid "with-body-and-comments" $'test(cli): cover validator edge cases\n\nExtra context.\n# comment'

assert_invalid "missing-prefix" "update README" "use type(scope): subject"
assert_invalid "missing-colon" "feat(cli) add commit hook installer" "use type(scope): subject"
assert_invalid "blank-subject" "feat:      " "subject must include non-whitespace text"
assert_invalid "vague-subject" "chore: update" "subject is too vague"
assert_invalid "trailing-period" "docs: explain local hook setup." "should not end with a period"
assert_invalid "long-subject" "feat(cli): this subject line is intentionally much too long for the validator to allow through safely" "72 characters or fewer"
assert_invalid "merge-without-summary" "Merge " "exception commits must include non-whitespace text"
assert_invalid "revert-without-summary" "Revert " "exception commits must include non-whitespace text"
assert_invalid "fixup-without-summary" "fixup! " "exception commits must include non-whitespace text"
assert_invalid "squash-without-summary" "squash! " "exception commits must include non-whitespace text"
