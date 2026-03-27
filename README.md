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

This installs a runtime copy into `~/.nightshift-yolo` and links `nightshift-yolo`
from `~/.local/bin` by default. Override paths with:

- `NIGHTSHIFT_YOLO_INSTALL_DIR`
- `NIGHTSHIFT_YOLO_BIN_DIR`

Install copies only runtime files (`bin/`, `scripts/`, `docker/`, `Dockerfile`,
`VERSION`) plus `nightshift-yolo.yaml.sample` into the install directory.

## Quickstart

From the workspace root:

```bash
nightshift-yolo preflight
nightshift-yolo dependency-risk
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

Preview Copilot request budgeting (example: 1200 premium requests/month):

```bash
nightshift-yolo config --copilot --copilot-monthly-requests 1200
```

To actually run with those settings, pass the same flags to `start` (or set env/YAML defaults):

```bash
nightshift-yolo start --copilot --copilot-monthly-requests 1200
```

This maps to `budget.per_provider.copilot` in the rendered Nightshift config using
`ceil(monthly_requests / 4)` so Nightshift's Copilot budget math tracks request quotas better.

Preview API billing with calibration disabled:

```bash
nightshift-yolo config --billing-mode api --no-calibrate
```

To run with those settings, pass the same flags to `start`:

```bash
nightshift-yolo start --billing-mode api --no-calibrate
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

`config` is read-only and side-effect free. It does not save flags for later `start` runs.
If you want the same settings when starting, pass the same flags to `start` (or set
them via environment variables / YAML defaults).

Run with budget checks bypassed inside Nightshift (`nightshift run --ignore-budget`):

```bash
nightshift-yolo start --ignore-budget
```

`--ignore-budget` is only applied when Copilot is the sole enabled provider. If Codex is enabled, launcher keeps budget checks on.

Run detached with provider and budget overrides:

```bash
nightshift-yolo start --copilot --max-percent 70 --reserve-percent 20
```

## Dependency risk scanning

`nightshift-yolo dependency-risk` is a read-only, static report over the launcher's own runtime files.

It currently checks for:

- floating Docker base image tags in `Dockerfile`
- unpinned `apt-get install` packages in `Dockerfile`
- runtime resolution of the latest Nightshift, Codex, and Copilot versions in `bin/nightshift-yolo`
- build/host assumptions such as `docker build --pull` and host-side `node -e` helpers

It does not query live CVE feeds, external advisory services, or transitive dependency graphs. Treat the output as deterministic supply-chain and maintenance heuristics, not a full vulnerability audit.

Example:

```bash
nightshift-yolo dependency-risk
```

## YAML defaults

`nightshift-yolo` can read a launcher defaults YAML file. By default it looks for:

- `nightshift-yolo.yaml` in the install/repo directory
- `.nightshift-yolo.yaml` in the install/repo directory

You can also point to a file explicitly:

```bash
nightshift-yolo start --config-file ~/my-nightshift-yolo.yaml
```

After install, a starter file is available at:

- `~/.nightshift-yolo/nightshift-yolo.yaml.sample`

Copy it to `~/.nightshift-yolo/nightshift-yolo.yaml` and edit as needed.

Precedence is: CLI flags > environment variables > YAML defaults > built-in defaults.

Example YAML:

```yaml
providers:
  codex: false
  copilot: true

budget:
  max_percent: 80
  reserve_percent: 20
  billing_mode: subscription
  calibrate_enabled: true
  snapshot_interval: 30m
  copilot_monthly_requests: 1200

projects:
  include:
    - repo-a
  exclude:
    - repo-b

run:
  ignore_budget: true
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
- `NIGHTSHIFT_YOLO_WEEKLY_TOKENS`
- `NIGHTSHIFT_YOLO_COPILOT_MONTHLY_REQUESTS`
- `NIGHTSHIFT_YOLO_IGNORE_BUDGET`
- `NIGHTSHIFT_YOLO_CONFIG_FILE`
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
- SSH auth availability when any resolved repo uses SSH remotes (`~/.ssh` key material mounted into the container)

Warnings do not block `start`, but hard failures do.

## Status and drift

`nightshift-yolo status` reports the workspace path, container name, current container status, the last generated config path, the last launch event metadata, normalized provider/budget/project fields, and whether those values drift from what the launcher would generate now for the workspace.

Launcher state is persisted under `last-launch.env` using normalized categories such as `LAUNCH_EVENT_*`, `LAUNCH_RUNTIME_*`, `LAUNCH_PROVIDER_*`, `LAUNCH_BUDGET_*`, and `LAUNCH_PROJECT_COUNT`. The CLI surfaces the same taxonomy with labels like `Providers enabled`, `Budget max percent`, and `Project paths`.

## Requirements

Host requirements:

- Docker with a running daemon
- Node.js on the host for launcher-side project discovery helpers
- Git available on the host
- A valid Codex login in `~/.codex` for Codex runs
- Copilot auth material in `~/.copilot` for Copilot runs
- GitHub CLI auth for Copilot-enabled runs and future PR-capable workflows
- SSH key material in `~/.ssh` for SSH remotes (mounted into the container)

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
