# Nightshift YOLO Budget + Control Spec

## Overview

`nightshift-yolo` already makes it easy to run Nightshift in detached Docker mode with Codex and GitHub Copilot. The next iteration should make it practical for a developer who is comfortable giving Nightshift most, but not all, of their quota.

The core target user is a developer who wants Nightshift to run aggressively in the background, prefers Codex and/or Copilot, and wants a simple way to cap Nightshift at roughly 80% of available quota without hand-editing generated config files.

## Problem Statement

Today the launcher is optimized for "start it and let it run," but it has several sharp edges for quota-aware users:

- Budget settings are hard-coded to 100% usage with no reserve.
- Generated config is overwritten on each run, so local manual edits do not stick.
- Provider selection only supports coarse enable/disable and static preference ordering.
- Repo discovery is broad but not controllable enough for real workspaces.
- Startup validation is weak, especially for auth and detached-container failures.
- Runtime status does not expose the information a user needs to trust background automation.

## Goals

- Make quota usage a first-class launcher feature.
- Support a user workflow where Nightshift can use about 80% of quota by default.
- Preserve the current fast path for users who want a simple YOLO runner.
- Improve trust by making startup, discovery, and runtime state visible.
- Make provider behavior easier to understand and control.

## Non-Goals

- Replacing Nightshift's internal budgeting logic.
- Building a full UI; this remains a CLI-first tool.
- Implementing provider-specific quota accounting beyond what Nightshift exposes.
- Managing nested monorepo packages as separate units unless Nightshift itself needs that model.

## Target User Stories

- As a developer, I can say "use 80% of my quota" without editing YAML.
- As a developer, I can keep a reserve for manual Codex/Copilot use outside Nightshift.
- As a developer, I can see exactly which repos Nightshift will touch before it starts.
- As a developer, I can exclude sensitive or noisy repos from automation.
- As a developer, I can confirm that Codex, Copilot, GitHub auth, and SSH are actually usable before the detached loop starts.
- As a developer, I can understand whether Nightshift is healthy and what configuration it is currently running with.

## Functional Requirements

### 1. Budget Controls

Add first-class budget controls to the launcher and generated config.

Required CLI options:

- `--max-percent <N>`
- `--reserve-percent <N>`
- `--billing-mode <mode>`
- `--calibrate` / `--no-calibrate`
- `--snapshot-interval <duration>`

Required behavior:

- Defaults should support the quota-aware user persona.
- Recommended new defaults:
  - `max_percent: 80`
  - `reserve_percent: 20`
  - `billing_mode: subscription`
  - `calibrate_enabled: true`
- These values must be written into generated config.
- These values must be visible in `start --dry-run`, `config`, and `status` output.
- Equivalent environment variables should be supported for unattended use.

Validation rules:

- Percent values must be integers from 0 to 100.
- `max_percent + reserve_percent` must not exceed 100 unless Nightshift explicitly allows overlapping semantics.
- Invalid values must fail fast with a clear error message.

### 2. Persistent User Intent

Users should not need to patch generated YAML by hand.

Required behavior:

- All user-set launcher options that affect generated config must round-trip through CLI and env vars.
- `nightshift-yolo config` must show both the config path and an easy-to-read summary of effective settings.
- The tool may continue generating config on each run, but generated config must fully reflect the user's declared options.

Optional follow-up:

- Add support for a checked-in or local override file such as `.nightshift-yolo.yaml` at the workspace root.

### 3. Provider Control

Provider behavior needs to be clearer and more expressive.

Required behavior:

- Keep existing provider flags: `--codex`, `--copilot`, `--codex --copilot`.
- Preserve provider preference ordering in generated config.
- Show enabled providers and preference order in `config`, `start --dry-run`, and `status`.

Gap to address explicitly in docs:

- If Nightshift does not support provider-specific budget partitioning, document that this launcher supports preference ordering only, not "Codex until 80%, then Copilot."

Optional follow-up:

- If Nightshift later supports richer provider routing, expose it through launcher flags.

### 4. Project Selection Controls

Repo discovery should remain automatic, but users need more control.

Required CLI options:

- `--include <path>` repeatable
- `--exclude <path>` repeatable
- `--projects-file <path>` optional manifest input

Required behavior:

- Existing activity-based discovery remains available.
- `--include` forces inclusion of a repo even if it falls outside the activity window.
- `--exclude` removes a repo from the final project list.
- `--projects-file` allows an explicit curated list of project paths.
- The final project list must be shown in `config` and `start --dry-run`.

Out of scope for first pass:

- Deep recursive repo scanning by default.

### 5. Preflight Checks

Add a preflight command to reduce detached-run surprises.

Required command:

- `nightshift-yolo preflight`

Required checks:

- Docker CLI present
- Docker daemon reachable
- Workspace path exists
- At least one project resolves after include/exclude filtering
- Generated config is valid and written successfully
- Codex auth material available when Codex is enabled
- Copilot auth material available when Copilot is enabled
- GitHub CLI auth available when PR operations are expected
- SSH agent/socket availability when SSH remotes are in use

Required output:

- A concise pass/fail summary
- Warnings for soft failures
- Suggested fixes for each failing check
- Effective provider and budget settings
- Final project list

### 6. Better Runtime Status

`status` should answer "is this healthy and what is it doing?"

Required behavior:

- Keep current container status information.
- Add config summary to `status`.
- Report:
  - workspace path
  - container name
  - enabled providers and preference order
  - budget settings
  - active project count
  - whether the last generated config exists
- If the container is stopped or exited, surface that clearly.

Optional follow-up:

- Store and show last run timestamp and exit code.

### 7. Startup Failure Visibility

Detached mode should fail more transparently.

Required behavior:

- `start` should run preflight checks before launching the container.
- If the container exits immediately after startup, `start` should detect that and surface recent logs.
- `start --foreground` should remain available for debugging.

### 8. Version Predictability

Background automation still needs visible tool versions, even if the launcher tracks upstream `latest` by default.

Required behavior:

- Default Nightshift, Codex, and Copilot integrations to `latest`.
- Do not present these defaults as pinned or stable.
- Document the effective versions in `version` or `preflight` output.

## CLI Changes

### New Commands

- `nightshift-yolo preflight [existing common flags]`

### New Common Flags

- `--max-percent N`
- `--reserve-percent N`
- `--billing-mode MODE`
- `--calibrate`
- `--no-calibrate`
- `--snapshot-interval DURATION`
- `--include PATH`
- `--exclude PATH`
- `--projects-file PATH`

### Updated Help Text

Help output should:

- advertise budget controls as a core feature
- show the default budget posture
- explain provider preference behavior clearly
- mention preflight as the recommended first step

## Environment Variables

Add environment variable support for all new common flags.

Suggested names:

- `NIGHTSHIFT_YOLO_MAX_PERCENT`
- `NIGHTSHIFT_YOLO_RESERVE_PERCENT`
- `NIGHTSHIFT_YOLO_BILLING_MODE`
- `NIGHTSHIFT_YOLO_CALIBRATE_ENABLED`
- `NIGHTSHIFT_YOLO_SNAPSHOT_INTERVAL`
- `NIGHTSHIFT_YOLO_INCLUDE`
- `NIGHTSHIFT_YOLO_EXCLUDE`
- `NIGHTSHIFT_YOLO_PROJECTS_FILE`

For repeatable include/exclude values, use a documented delimiter or allow repeated flags only and keep env support minimal.

## Config Generation Requirements

The generated Nightshift config must include, when set:

- `budget.mode`
- `budget.max_percent`
- `budget.reserve_percent`
- `budget.billing_mode`
- `budget.calibrate_enabled`
- `budget.snapshot_interval`
- `providers.preference`
- enabled provider blocks
- final filtered `projects`

The generator should be the single source of truth for computed config.

## Documentation Requirements

Update `README.md` to include:

- quota-aware quickstart examples
- an "80% quota" example
- provider behavior limitations
- preflight usage
- project include/exclude examples
- explicit dependency requirements, including any host runtime dependency that remains

Update `TECHNICAL.md` to include:

- how budget settings flow from CLI/env to config
- what preflight validates
- how project filtering is applied
- version pinning strategy

## Testing Requirements

Add or update tests for:

- budget flags rendering into generated config
- invalid budget inputs failing with clear errors
- default budget settings matching the new desired posture
- include/exclude/project-file behavior
- preflight success and failure cases
- status output including budget and provider summary
- immediate container failure detection logic where practical

## Open Questions

- Does Nightshift itself expose enough budget state to report live quota consumption, or can this tool only show configured limits?
- Does Nightshift support validation of generated config directly, and should preflight call it?

## Resolved Decisions

### Budget and Config Semantics

- Resolved: `--billing-mode` accepts `subscription` and `api` only, matching Nightshift's current config model and validation.
- Resolved: `--snapshot-interval` uses Go-style duration strings such as `30m`, `1h`, and `90s`.
- Resolved: do not allow overlapping budget semantics in the launcher. Validate that `max_percent + reserve_percent <= 100`.
- Resolved: precedence order is CLI flags > environment variables > `.nightshift-yolo.yaml` > built-in defaults.
- Resolved: `config`, `status`, and `start --dry-run` should share a common core summary covering workspace path, provider enablement and preference order, budget settings, generated config path/status, project count, and final project list. Each command may add command-specific details on top of that shared core.

### Provider Behavior

- Resolved: when both `--codex` and `--copilot` are enabled, use a fixed default order of `codex, copilot`. Do not vary order by work size or task type unless Nightshift later adds explicit support for that routing model.
- Resolved: if no provider flags are passed, enable both `codex` and `copilot` by default, with `codex` preferred first.

### Project Selection

- Resolved: `--include` and `--exclude` may point at either a repo root or a subdirectory; subdirectory paths resolve to the containing repo.
- Resolved: user-facing project paths are workspace-relative only.
- Resolved: `--projects-file` uses plain text with one workspace-relative project path per line.
- Resolved: if a repo matches both include and exclude rules, exclude wins.
- Resolved: repeatable include/exclude environment variables use a colon-delimited list of workspace-relative paths.

### Preflight and Runtime Behavior

- Resolved: Codex auth is considered available when the expected auth material exists under `~/.codex` and can be mounted into the container; missing auth is a hard preflight failure when Codex is enabled.
- Resolved: Copilot auth is considered available when GitHub CLI auth is valid and Copilot CLI/auth material is present; missing Copilot prerequisites are a hard preflight failure when Copilot is enabled.
- Resolved: GitHub CLI auth is a hard requirement when Copilot is enabled or when the configured workflow may create PRs; otherwise it may be reported as not required.
- Resolved: determine SSH remote usage by inspecting git remotes for each resolved project and treating `git@...` and `ssh://...` URLs as SSH remotes.
- Resolved: if preflight reports warnings but no hard failures, `start` continues by default while surfacing the warnings clearly.
- Resolved: `start` should treat the container as an immediate startup failure if it exits within 10 seconds after launch.
- Resolved: when startup fails, surface the last 50 log lines.
- Resolved: `status` should report both whether the last generated config exists and, when possible, whether the running container matches the current effective config.

### Versioning and Overrides

- Resolved: Nightshift, Codex, and Copilot should default to `latest` rather than pinned versions.
- Resolved: `version` should report the launcher version plus the effective Nightshift, Codex, and Copilot versions in use.
- Resolved: if `.nightshift-yolo.yaml` is added later, it should support both checked-in team defaults and local developer overrides.

## Recommended Delivery Plan

### Phase 1

- Add budget flags and env vars
- Update config generation
- Update `config` and `start --dry-run` summaries
- Add tests and docs

### Phase 2

- Add include/exclude/project-file support
- Add `preflight`
- Improve detached startup failure reporting

### Phase 3

- Improve `status`
- Add version pinning and version reporting
- Evaluate richer provider controls if Nightshift adds support

## Acceptance Criteria

- A user can run `nightshift-yolo start --max-percent 80 --reserve-percent 20` and see those values reflected in generated config and summary output.
- A user can run `nightshift-yolo preflight` and get a clear pass/fail report before starting detached mode.
- A user can include or exclude repos without editing generated YAML by hand.
- A user can inspect `status` and understand providers, budget posture, and project scope.
- Docs clearly explain what is and is not possible for Codex/Copilot quota sharing.
