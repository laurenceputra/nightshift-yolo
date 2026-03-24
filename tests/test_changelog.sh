#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT}/tests/helpers.sh"

WORKDIR="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}"' EXIT

GROUPED_REPO="${WORKDIR}/grouped-repo"
make_repo "${GROUPED_REPO}" '2024-02-01T00:00:00Z'
make_tag "${GROUPED_REPO}" 'v0.1.0'
make_commit "${GROUPED_REPO}" '2024-02-02T00:00:00Z' 'docs: explain changelog generation'
make_commit "${GROUPED_REPO}" '2024-02-02T12:00:00Z' 'feat:'
make_commit "${GROUPED_REPO}" '2024-02-03T00:00:00Z' 'feat: add release draft generation'
make_commit "${GROUPED_REPO}" '2024-02-04T00:00:00Z' 'fix(ui): recover summary output'
make_commit "${GROUPED_REPO}" '2024-02-05T00:00:00Z' 'refactor: simplify git parsing'
make_commit "${GROUPED_REPO}" '2024-02-06T00:00:00Z' 'ci: refresh workflow matrix'
make_commit "${GROUPED_REPO}" '2024-02-07T00:00:00Z' 'chore: refresh fixtures'
make_commit "${GROUPED_REPO}" '2024-02-08T00:00:00Z' 'Improve operator guidance'

default_output="$("${ROOT}/bin/nightshift-yolo" changelog --workspace "${GROUPED_REPO}")"
assert_contains "${default_output}" '# Changelog'
assert_contains "${default_output}" '## Unreleased - 2024-02-08'
assert_contains "${default_output}" 'Generated from `v0.1.0..HEAD` for `grouped-repo`.'
assert_contains "${default_output}" '### Features'
assert_contains "${default_output}" '- add release draft generation'
assert_contains "${default_output}" '### Fixes'
assert_contains "${default_output}" '- recover summary output'
assert_contains "${default_output}" '### Maintenance'
assert_contains "${default_output}" '- simplify git parsing'
assert_contains "${default_output}" '### Other'
assert_contains "${default_output}" '- Improve operator guidance'
assert_not_contains "${default_output}" 'docs: explain changelog generation'
assert_not_contains "${default_output}" '- feat:'
assert_not_contains "${default_output}" 'ci: refresh workflow matrix'
assert_not_contains "${default_output}" 'chore: refresh fixtures'

RANGE_REPO="${WORKDIR}/range-repo"
make_repo "${RANGE_REPO}" '2024-03-01T00:00:00Z'
make_tag "${RANGE_REPO}" 'v1.0.0'
make_commit "${RANGE_REPO}" '2024-03-02T00:00:00Z' 'feat: add cli switch'
make_commit "${RANGE_REPO}" '2024-03-03T00:00:00Z' 'fix: repair output path'
make_tag "${RANGE_REPO}" 'v1.1.0'
make_commit "${RANGE_REPO}" '2024-03-04T00:00:00Z' 'fix: follow-up patch'

range_output="$("${ROOT}/bin/nightshift-yolo" changelog --workspace "${RANGE_REPO}" --from-ref v1.0.0 --to-ref v1.1.0)"
assert_contains "${range_output}" '## v1.1.0 - 2024-03-03'
assert_contains "${range_output}" 'Generated from `v1.0.0..v1.1.0` for `range-repo`.'
assert_contains "${range_output}" '- add cli switch'
assert_contains "${range_output}" '- repair output path'
assert_not_contains "${range_output}" 'follow-up patch'

output_path="${WORKDIR}/artifacts/changelog.md"
write_output="$("${ROOT}/bin/nightshift-yolo" changelog --workspace "${RANGE_REPO}" --from-ref v1.1.0 --output "${output_path}")"
assert_contains "${write_output}" "Wrote changelog to ${output_path}"
assert_not_contains "${write_output}" '# Changelog'

file_output="$(<"${output_path}")"
assert_contains "${file_output}" '# Changelog'
assert_contains "${file_output}" 'Generated from `v1.1.0..HEAD` for `range-repo`.'
assert_contains "${file_output}" '- follow-up patch'

tagged_head_output="$("${ROOT}/bin/nightshift-yolo" changelog --workspace "${RANGE_REPO}" --to-ref v1.1.0)"
assert_contains "${tagged_head_output}" '## v1.1.0 - 2024-03-03'
assert_contains "${tagged_head_output}" 'Generated from `v1.0.0..v1.1.0` for `range-repo`.'
assert_contains "${tagged_head_output}" '- add cli switch'
assert_contains "${tagged_head_output}" '- repair output path'
assert_not_contains "${tagged_head_output}" 'No user-facing changes found'
assert_not_contains "${tagged_head_output}" 'follow-up patch'

FILTERED_REPO="${WORKDIR}/filtered-repo"
make_repo "${FILTERED_REPO}" '2024-04-01T00:00:00Z'
make_tag "${FILTERED_REPO}" 'v2.0.0'
make_commit "${FILTERED_REPO}" '2024-04-02T00:00:00Z' 'docs: document release cadence'
make_commit "${FILTERED_REPO}" '2024-04-03T00:00:00Z' 'test: cover changelog output'

empty_output="$("${ROOT}/bin/nightshift-yolo" changelog --workspace "${FILTERED_REPO}")"
assert_contains "${empty_output}" 'No user-facing changes found in `v2.0.0..HEAD`.'

NO_TAG_REPO="${WORKDIR}/no-tag-repo"
make_repo "${NO_TAG_REPO}" '2024-05-01T00:00:00Z'
make_commit "${NO_TAG_REPO}" '2024-05-02T00:00:00Z' 'feat: bootstrap release notes'

full_history_output="$("${ROOT}/bin/nightshift-yolo" changelog --workspace "${NO_TAG_REPO}")"
assert_contains "${full_history_output}" 'Generated from full history through `HEAD` for `no-tag-repo`.'
assert_contains "${full_history_output}" '- bootstrap release notes'

FIRST_TAG_REPO="${WORKDIR}/first-tag-repo"
make_repo "${FIRST_TAG_REPO}" '2024-06-01T00:00:00Z'
make_commit "${FIRST_TAG_REPO}" '2024-06-02T00:00:00Z' 'feat: first stable release'
make_tag "${FIRST_TAG_REPO}" 'v1.0.0'

first_tag_output="$("${ROOT}/bin/nightshift-yolo" changelog --workspace "${FIRST_TAG_REPO}")"
assert_contains "${first_tag_output}" '## v1.0.0 - 2024-06-02'
assert_contains "${first_tag_output}" 'Generated from full history through `HEAD` for `first-tag-repo`.'
assert_contains "${first_tag_output}" '- first stable release'
assert_not_contains "${first_tag_output}" 'No user-facing changes found'
