#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT}/tests/helpers.sh"

WORKDIR="$(mktemp -d)"
TEST_HOME="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}" "${TEST_HOME}"' EXIT

export HOME="${TEST_HOME}"
export XDG_STATE_HOME="${WORKDIR}/state"

output="$("${ROOT}/bin/nightshift-yolo" dependency-risk --workspace "${WORKDIR}")"

assert_contains "${output}" 'Dependency risk scan: static/offline heuristics'
assert_contains "${output}" 'Floating Docker base image tag'
assert_contains "${output}" 'Unpinned apt-get install packages'
assert_contains "${output}" 'Runtime resolves latest upstream tool versions'
assert_contains "${output}" 'Docker builds always refresh upstream layers'
assert_contains "${output}" 'Host launcher depends on Node.js'
assert_contains "${output}" 'Source: Dockerfile:1'
assert_contains "${output}" 'Source: bin/nightshift-yolo (resolve_latest_nightshift_version, resolve_latest_npm_package_version, resolve_requested_tool_versions)'
assert_contains "${output}" 'Not checked: live vulnerability feeds'
assert_contains "${output}" 'Summary: 6 finding(s) — 2 high, 3 medium, 1 low.'
