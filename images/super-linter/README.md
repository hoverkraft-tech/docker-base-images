# super-linter

An opinionated Super-Linter image shared by local linting and GitHub Actions.

It extends `ghcr.io/super-linter/super-linter:slim` and runs its stock linter after applying shared toolchain defaults and installing fallback commitlint rules. Explicit environment variables take precedence over the image defaults.

The published image runs as root, as required by GitHub Docker actions. For local use, pass the host `UID` and `GID` as build arguments so fixes preserve file ownership. When used as a base image, `ONBUILD` hooks apply the child build’s `UID` and `GID` to `/github/home` and its runtime user; both default to `1000`.

## Included behavior

- defaults `RUN_LOCAL=false` when `GITHUB_ACTIONS=true`, otherwise `RUN_LOCAL=true`
- defaults `USE_FIND_ALGORITHM=true` for local runs; CI uses Super-Linter's Git discovery and summary defaults
- defaults `GOTOOLCHAIN=local` to use the compiler bundled with golangci-lint
- makes the bundled TFLint plugins available to non-root users without a separate installation
- defaults `VALIDATE_GO=false` when the workspace has a root `go.mod` and module linting is enabled; `GO_MODULES` checks all packages, while standalone projects retain `GO`
- uses the root `pyproject.toml` for Black and isort unless an explicit config filename or a dedicated rules file is provided
- defaults `LOG_LEVEL=WARN`
- uses Super-Linter's `LOG_FILE=super-linter.log` default; enable file logging with `CREATE_LOG_FILE=true`
- defaults `IGNORE_GITIGNORED_FILES=true`
- defaults `KUBERNETES_KUBECONFORM_SCHEMA_LOCATIONS="https://raw.githubusercontent.com/hoverkraft-tech/crds-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json"`
- defaults `KUBERNETES_KUBECONFORM_OPTIONS` from `KUBERNETES_KUBECONFORM_SCHEMA_LOCATIONS` as `-schema-location default` plus one `-schema-location` per entry
- defaults `VALIDATE_JAVASCRIPT_TOOLCHAIN=biome`
- defaults `VALIDATE_PYTHON_TOOLCHAIN=ruff-format`
- supports overriding `VALIDATE_JAVASCRIPT_TOOLCHAIN=biome|eslint-prettier`
- supports overriding `VALIDATE_PYTHON_TOOLCHAIN=black|ruff-format`
- fails fast on unsupported toolchain names
- bundles the Hoverkraft commitlint preset as a global fallback without writing configuration in the workspace
- respects `VALIDATE_GIT_COMMITLINT=false`; with toolchain selectors enabled, explicit `true` keeps commitlint enabled without restricting other validators
- accepts `$/` self-repository action and reusable workflow references with both default and project-provided Actionlint configurations

## Helm schema validation

Kubeconform validates rendered Helm manifests when Super-Linter selects files
under a chart's `templates/` directory. Rendering uses an isolated copy of the
chart, restores locked dependencies and checks every `ci/*-values.yaml` scenario,
or the default values when no scenario exists. Rendering and schema failures
both fail linting. Source charts are not modified.

Ordinary manifests and standard input keep Kubeconform's native behavior. Existing
schema locations, Kubernetes versions and other command-line options still apply.

## JSCPD configuration

Configure copy/paste detection in your project's `.github/linters/.jscpd.json`:

```json
{
  "noGitignore": false
}
```

Set `noGitignore` to `false` to exclude Git-ignored files, or `true` to include them.
This setting operates independently of `IGNORE_GITIGNORED_FILES`.

## Testing

Run `make test super-linter` from the repository root.
JSCPD checks run the image entrypoint at container startup, with a fresh container for each configuration.
Each check has a 60-second startup deadline and verifies the linter exit code and duplication report.

## Usage

Build the image with the current host UID and GID so bind-mounted files stay writable:

```bash
docker build \
  --platform linux/amd64 \
  --build-arg UID="$(id -u)" \
  --build-arg GID="$(id -g)" \
  --tag linter:latest \
  images/super-linter
```

When you build a child image from this base, pass the same build args to the child build and the `ONBUILD` hooks will apply them automatically:

```dockerfile
FROM ghcr.io/hoverkraft-tech/docker-base-images/super-linter:2.0.0
```

```bash
docker build \
  --platform linux/amd64 \
  --build-arg UID="$(id -u)" \
  --build-arg GID="$(id -g)" \
  --tag my-super-linter-child:latest \
  .
```

Run it against the current workspace using Git file discovery and the current
branch as `DEFAULT_BRANCH`:

```bash
DEFAULT_WORKSPACE="$(pwd)"; \
LINTER_IMAGE="linter:latest"; \
VOLUME="$DEFAULT_WORKSPACE:$DEFAULT_WORKSPACE"; \
DEFAULT_BRANCH="$(git -C "$DEFAULT_WORKSPACE" rev-parse --abbrev-ref HEAD 2>/dev/null)"; \
docker run \
  --platform=linux/amd64 \
  -v "$VOLUME" \
  --rm \
  -e DEFAULT_WORKSPACE="$DEFAULT_WORKSPACE" \
  -e DEFAULT_BRANCH="$DEFAULT_BRANCH" \
  -e USE_FIND_ALGORITHM=false \
  -e FILTER_REGEX_INCLUDE='.*' \
  "$LINTER_IMAGE"
```

For a Makefile helper, build the project's Dockerfile from the current directory
(`.`) and use `$(1)` for additional Docker options:

```make
DEFAULT_WORKSPACE="$(CURDIR)"; \
LINTER_IMAGE="linter:latest"; \
VOLUME="$$DEFAULT_WORKSPACE:$$DEFAULT_WORKSPACE"; \
DEFAULT_BRANCH="$$(git -C "$$DEFAULT_WORKSPACE" rev-parse --abbrev-ref HEAD 2>/dev/null)"; \
docker build --platform=linux/amd64 --build-arg UID=$(shell id -u) --build-arg GID=$(shell id -g) --tag $$LINTER_IMAGE .; \
docker run \
 --platform=linux/amd64 \
 -v $$VOLUME \
 --rm \
 -e DEFAULT_WORKSPACE="$$DEFAULT_WORKSPACE" \
 -e DEFAULT_BRANCH="$$DEFAULT_BRANCH" \
 -e USE_FIND_ALGORITHM=false \
 -e FILTER_REGEX_INCLUDE="$(filter-out $@,$(MAKECMDGOALS))" \
 $(1) \
 $$LINTER_IMAGE
```

## Toolchain selectors

Set one of these environment variables when you want the image to disable conflicting validators for you:

```bash
docker run \
  --platform linux/amd64 \
  -e DEFAULT_WORKSPACE="$(pwd)" \
  -e VALIDATE_JAVASCRIPT_TOOLCHAIN=biome \
  -v "$(pwd):$(pwd)" \
  --rm \
  linter:latest
```

Available values:

- `VALIDATE_JAVASCRIPT_TOOLCHAIN=biome`
- `VALIDATE_JAVASCRIPT_TOOLCHAIN=eslint-prettier`
- `VALIDATE_PYTHON_TOOLCHAIN=black`
- `VALIDATE_PYTHON_TOOLCHAIN=ruff-format`

To use Super-Linter's native validator allowlist, set both toolchain selectors to
empty strings and enable the desired `VALIDATE_*` variables. For example,
`VALIDATE_GIT_COMMITLINT=true` then selects only commit message validation.
Super-Linter accepts either `true` flags (an allowlist) or `false` flags (exclusions),
not a mixture of both. The automatic toolchain selectors use exclusions.

## GitHub Actions

Use the same image release as local linting. GitHub provides the workspace, event
metadata, and command files to the Docker action:

```yaml
- uses: docker://ghcr.io/hoverkraft-tech/docker-base-images/super-linter:2.0.0
  env:
    GITHUB_TOKEN: ${{ github.token }}
    DEFAULT_BRANCH: ${{ github.event.repository.default_branch }}
    VALIDATE_ALL_CODEBASE: "false"
```

Check out the full Git history before running the image when validating changed
files. The reusable [linter workflow](https://github.com/hoverkraft-tech/ci-github-common/blob/main/.github/workflows/linter.yml)
provides checkout, input mapping, dependency installation for Prettier plugins,
and additional CodeQL and action-pinning jobs.

Install project dependencies before local linting when configuration references
Prettier plugins. The image uses those dependencies from the mounted workspace.

### Actionlint self-repository references

The image adds two narrow Actionlint `-ignore` patterns for the unsupported
`$/` reference-format diagnostics described in [actionlint#711](https://github.com/rhysd/actionlint/issues/711).
They apply to step actions and reusable workflow calls, including projects with
their own Actionlint configuration. Other diagnostics remain enabled, and
arguments supplied through `GITHUB_ACTIONS_COMMAND_ARGS` are preserved.

## Commitlint configuration

The image bundles
[`@hoverkraft/commitlint-config`](https://github.com/hoverkraft-tech/commitlint-config)
from its lockfile at build time. Conventional types, required subjects and
whitespace rules remain blocking. Subject casing and line lengths produce
warnings for contributors and bots. The image release pins the policy version.

Repositories can extend `@hoverkraft/commitlint-config` without creating a root
npm manifest, installing dependencies or downloading the preset at lint time.
Local commit hooks need their own installed CLI and presets. Nx workspaces also
keep `@commitlint/config-nx-scopes` and install workspace dependencies so the Nx
project graph is available.

Commitlint discovers project configuration itself, including parent directories
and the `commitlint` field in `package.json` or `package.yaml`. Project rules take
precedence over the bundled rules. Locally installed presets also take precedence
over the bundled preset.

The entrypoint installs the bundled rules in
`${XDG_CONFIG_HOME:-$HOME/.config}/commitlint/config.cjs` when no global
configuration exists. This supports GitHub Actions' mounted home directory and
leaves the workspace untouched. Existing global configuration is preserved.
Set `VALIDATE_GIT_COMMITLINT=false` to disable commit message validation and
fallback installation.
