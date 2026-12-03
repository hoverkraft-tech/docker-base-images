#!/bin/sh
set -eu

workspace=$(mktemp -d)
cd "$workspace"
git init --quiet --initial-branch=main
git config user.name Test
git config user.email test@example.com
git commit --quiet --allow-empty -m 'feat: initialize fixture'
git commit --quiet --allow-empty -m 'feat!: change the fixture contract'
git commit --quiet --allow-empty -m 'build(deps): Bump a-dependency-with-a-long-name from version-one to version-two in the shared dependency update group'

export DEFAULT_WORKSPACE="$workspace"
export VALIDATE_JAVASCRIPT_TOOLCHAIN='' VALIDATE_PYTHON_TOOLCHAIN=''
export VALIDATE_GIT_COMMITLINT=true ENFORCE_COMMITLINT_CONFIGURATION_CHECK=true

log_file=$(mktemp)
if ! /usr/local/bin/super-linter-entrypoint >"$log_file" 2>&1; then
	cat "$log_file"
	exit 1
fi

git commit --quiet --allow-empty -m 'invalid commit message'
if /usr/local/bin/super-linter-entrypoint >"$log_file" 2>&1; then
	echo 'Expected the invalid commit message to fail validation' >&2
	exit 1
fi
if ! grep -q 'type-empty' "$log_file"; then
	cat "$log_file"
	exit 1
fi
test -z "$(git status --porcelain)"

# Resolve the bundled preset from a consumer config without an npm project.
printf '%s\n' '{"extends":["@hoverkraft/commitlint-config"]}' >.commitlintrc.json
printf '%s\n' 'build(deps): Bump a dependency' | commitlint
test ! -e package.json
test ! -d node_modules

# Repository severity overrides remain blocking.
printf '%s\n' '{"extends":["@hoverkraft/commitlint-config"],"rules":{"subject-case":[2,"never",["sentence-case"]]}}' >.commitlintrc.json
if printf '%s\n' 'build(deps): Bump a dependency' | commitlint >"$log_file" 2>&1; then
	echo 'Expected the repository subject-case error to fail validation' >&2
	exit 1
fi
if ! grep -q 'subject-case' "$log_file"; then
	cat "$log_file"
	exit 1
fi
