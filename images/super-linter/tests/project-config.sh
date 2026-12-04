#!/bin/sh
set -eu

workspace="$(mktemp -d)"
trap 'rm -rf "$workspace"' EXIT
export DEFAULT_WORKSPACE="$workspace" GITHUB_WORKSPACE="$workspace"
export SUPER_LINTER_ENTRYPOINT=/bin/sh
entrypoint=/usr/local/bin/super-linter-entrypoint

# Standalone Go files stay enabled. The image's toolchain can be overridden.
"$entrypoint" -e <<'SH'
test "${VALIDATE_GO-unset}" = unset; test "$GOTOOLCHAIN" = local
SH
GOTOOLCHAIN=auto "$entrypoint" -e <<'SH'
test "$GOTOOLCHAIN" = auto
SH
printf 'module example.test/app\ngo 1.27\n' >"$workspace/go.mod"
"$entrypoint" -e <<'SH'
test "$VALIDATE_GO" = false; test "${VALIDATE_GO_MODULES-unset}" = unset
SH
VALIDATE_GO=true "$entrypoint" -e <<'SH'
test "$VALIDATE_GO" = true
SH
VALIDATE_GO_MODULES=false "$entrypoint" -e <<'SH'
test "${VALIDATE_GO-unset}" = unset
SH

mkdir -p "$workspace/.github/linters" "$workspace/config/lint"
cat >"$workspace/pyproject.toml" <<'TOML'
[tool.black]
line-length = 100
[tool.isort]
profile = "black"
TOML
for rules_path in .github/linters config/lint . /; do
	LINTER_RULES_PATH="$rules_path" "$entrypoint" -e <<'SH'
		test "$(realpath "$DEFAULT_WORKSPACE/$LINTER_RULES_PATH/$PYTHON_BLACK_CONFIG_FILE")" = "$DEFAULT_WORKSPACE/pyproject.toml"
		test "$PYTHON_BLACK_CONFIG_FILE" = "$PYTHON_ISORT_CONFIG_FILE"
SH
done
PYTHON_BLACK_CONFIG_FILE=custom.toml PYTHON_ISORT_CONFIG_FILE=custom.ini "$entrypoint" -e <<'SH'
	test "$PYTHON_BLACK_CONFIG_FILE" = custom.toml
	test "$PYTHON_ISORT_CONFIG_FILE" = custom.ini
SH
touch "$workspace/.github/linters/.python-black" "$workspace/.github/linters/.isort.cfg"
"$entrypoint" -e <<'SH'
test "${PYTHON_BLACK_CONFIG_FILE-unset}" = unset; test "${PYTHON_ISORT_CONFIG_FILE-unset}" = unset
SH
