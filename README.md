# nightshift-yolo

`nightshift-yolo` is a Dockerized launcher for running Nightshift against the repos in a workspace without editing tracked files inside those repos. It discovers projects, renders a Nightshift config, validates the environment with `preflight`, and then runs Nightshift in detached or foreground mode with Codex and/or GitHub Copilot.

## What it does

- Discovers recently active top-level git repos under a workspace root.
- Lets you cap Nightshift usage with first-class budget flags instead of hand-editing generated YAML.
- Supports provider preference ordering for Codex and Copilot.
- Lets you include, exclude, or fully curate the project list for a run.
- Resolves concrete Nightshift, Codex, and Copilot versions at runtime before Docker builds, so tool-install layers can stay cached until upstream versions actually change.
- Stores generated configs and launch metadata under a workspace-specific state directory outside managed repos.
- Surfaces preflight checks, runtime status, and config drift so detached runs are easier to trust.

## Install

Run from this repo:

```bash
./install.sh
```

If `~/.local/bin` is on your `PATH`, this installs `nightshift-yolo`.

`./install.sh` also enables repo-local git hooks for this checkout by pointing `core.hooksPath` at `.githooks/`. That keeps commit-message enforcement local to this repository instead of changing your global git configuration.

## Commit message format

This repo standardizes future commits with a lightweight Conventional Commits-style summary. Existing history is not rewritten.

Use one of these forms:

```text
type(scope): subject
type: subject
```

Allowed types:

- `build`
- `chore`
- `ci`
- `docs`
- `feat`
- `fix`
- `perf`
- `refactor`
- `style`
- `test`

Rules:

- `scope` is optional and should stay lowercase, for example `cli`, `docs`, or `docker/run-loop`
- `subject` should be specific, stay under 73 characters, and not end with a period
- vague summaries like `wip`, `update`, or `misc` are rejected
- merge, revert, `fixup!`, and `squash!` commits are allowed when they still include a non-empty summary

Examples:

```text
feat(cli): add commit hook installer
docs: explain local hook setup
fix(run-loop): handle empty status output
```

Invalid examples:

```text
update README
feat(cli) add hook installer
docs: update.
fixup!
```

To enable validation in your local checkout, run:

```bash
./install.sh
```

To check a commit message file manually:

```bash
./scripts/validate-commit-message.sh .git/COMMIT_EDITMSG
```

## Quickstart

From the workspace root:

```bash
nightshift-yolo preflight
nightshift-yolo start
nightshift-yolo status
nightshift-yolo logs
nightshift-yolo stop
```

## Quota-aware examples

Use the default 80/20 posture:

```bash
nightshift-yolo preflight
nightshift-yolo start
```

Set an explicit 80% cap and keep 20% in reserve:

```bash
nightshift-yolo start --max-percent 80 --reserve-percent 20
```

Use API billing with calibration disabled:

```bash
nightshift-yolo config --billing-mode api --no-calibrate
```

Render a dry run without writing the generated config or starting Docker:

```bash
nightshift-yolo start --dry-run
```

## Provider behavior

If you do not pass provider flags, the launcher enables both providers and prefers `codex` first.

- `--codex`: enable only Codex
- `--copilot`: enable only Copilot
- `--codex --copilot`: enable both explicitly

Provider routing is preference-only. This launcher does not support provider-specific quota partitioning such as "use Codex until 80%, then switch to Copilot."

## Project selection

Activity-based discovery remains the default, but you can override it per run.

Force-include a repo or subdirectory:

```bash
nightshift-yolo config --include repo-a --include repo-b/packages/service
```

Exclude a discovered repo:

```bash
nightshift-yolo config --exclude repo-b
```

Use a curated manifest instead of activity-based discovery:

```bash
cat > projects.txt <<'EOF'
# workspace-relative paths
repo-a
repo-b/packages/service
EOF

nightshift-yolo preflight --projects-file projects.txt
```

For unattended runs, `NIGHTSHIFT_YOLO_INCLUDE` and `NIGHTSHIFT_YOLO_EXCLUDE` accept colon-delimited workspace-relative paths.

## Common commands

Render the effective config and summary without persisting the generated config:

```bash
nightshift-yolo config --copilot
```

Run detached with provider and budget overrides:

```bash
nightshift-yolo start --copilot --max-percent 70 --reserve-percent 20
```

Debug in the foreground:

```bash
nightshift-yolo start --foreground --once
```

## Environment variables

All config-affecting flags available to `start`, `start --dry-run`, `config`, and `preflight` also have environment variable equivalents:

- `NIGHTSHIFT_YOLO_MAX_PERCENT`
- `NIGHTSHIFT_YOLO_RESERVE_PERCENT`
- `NIGHTSHIFT_YOLO_BILLING_MODE`
- `NIGHTSHIFT_YOLO_CALIBRATE_ENABLED`
- `NIGHTSHIFT_YOLO_SNAPSHOT_INTERVAL`
- `NIGHTSHIFT_YOLO_INCLUDE`
- `NIGHTSHIFT_YOLO_EXCLUDE`
- `NIGHTSHIFT_YOLO_PROJECTS_FILE`

Optional tool-version overrides:

- `NIGHTSHIFT_YOLO_NIGHTSHIFT_VERSION`
- `NIGHTSHIFT_YOLO_CODEX_VERSION`
- `NIGHTSHIFT_YOLO_COPILOT_VERSION`

`NIGHTSHIFT_YOLO_CALIBRATE_ENABLED` accepts `true`/`false`, `1`/`0`, `yes`/`no`, and `on`/`off`. CLI flags override environment variables. For repeatable include/exclude values, CLI flags replace the environment-provided list instead of appending to it.

## Preflight

`nightshift-yolo preflight` validates the run without writing the generated config to its normal state path.

It checks:

- Docker CLI availability
- Docker daemon reachability
- workspace existence
- final project resolution after include/exclude filtering
- local config rendering
- a pinned-image refresh using the latest concrete Nightshift, Codex, and Copilot versions resolved at runtime
- `nightshift doctor` and `nightshift run --dry-run --yes` inside the Docker image against the rendered temporary config
- Codex auth when Codex is enabled
- Copilot auth and GitHub CLI auth when Copilot is enabled
- SSH agent availability when any resolved repo uses SSH remotes

Warnings do not block `start`, but hard failures do.

## Status and drift

`nightshift-yolo status` reports the workspace path, container name, current container status, the last generated config path, the last launched provider and budget settings, and whether those values drift from what the launcher would generate now for the workspace.

## Requirements

Host requirements:

- Docker with a running daemon
- Node.js on the host for launcher-side project discovery helpers
- Git available on the host
- A valid Codex login in `~/.codex` for Codex runs
- Copilot auth material in `~/.copilot` for Copilot runs
- GitHub CLI auth for Copilot-enabled runs and future PR-capable workflows
- SSH agent access when any resolved repo uses SSH remotes

Container image version behavior:

- the launcher resolves the latest concrete Nightshift, Codex, and Copilot versions at runtime before building
- Docker builds use those resolved version numbers as build args instead of `latest`
- Docker builds run with `--pull`, so base images refresh when upstream base tags move
- if the resolved tool versions have not changed, Docker can reuse the cached install layers

## State layout

Per-workspace state lives under:

```text
$XDG_STATE_HOME/nightshift-yolo/<workspace-hash>/
```

If `XDG_STATE_HOME` is unset, the launcher falls back to `~/.local/state/nightshift-yolo/<workspace-hash>/` when possible.
