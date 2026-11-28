#!/usr/bin/env bash
# Tests for plan.sh. Run: bash .github/vendor/plan_test.sh
set -euo pipefail

plan=$(cd "$(dirname "$0")" && pwd)/plan.sh
failed=0

check() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    printf 'FAIL %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"
    failed=1
  fi
}

repo=$(mktemp -d)
trap 'rm -rf "$repo"' EXIT
cd "$repo"
git init -q -b main
git config user.email test@example.invalid
git config user.name test
commit() { git commit -q --allow-empty -m "$1"; }

commit one && git tag v0.9.0
commit two && git tag v0.19.2
commit three && git tag v0.20.0
commit four && git tag v0.21.0-rc.1
git switch -q -c vendor v0.19.2
commit pipeline
commit fix

# tags: the newest release (version order, not text order; no pre-releases), and the newest release under the branch.
out=$("$plan" tags vendor)
check "latest is the highest release" "latest=v0.20.0" "$(grep '^latest=' <<<"$out")"
check "base is the newest release under the branch" "base=v0.19.2" "$(grep '^base=' <<<"$out")"
check "version is latest without the v" "version=0.20.0" "$(grep '^version=' <<<"$out")"
check "head is the branch tip" "head=$(git rev-parse vendor)" "$(grep '^head=' <<<"$out")"

# tags: a branch with no release under it fails.
git switch -q --orphan stray
commit stray
if "$plan" tags stray >/dev/null 2>&1; then check "no base fails" "exit 1" "exit 0"; else check "no base fails" "exit 1" "exit 1"; fi

# decide: whether to build.
decide() { EVENT=$1 LATEST=$2 BASE=$3 HEAD=$4 PUBLISHED=$5 "$plan" decide | grep '^build='; }
check "new release builds" "build=true" "$(decide schedule v0.20.0 v0.19.2 abc abc)"
check "nothing published builds" "build=true" "$(decide schedule v0.20.0 v0.20.0 abc '')"
check "a new patch builds" "build=true" "$(decide schedule v0.20.0 v0.20.0 abc def)"
check "up to date on schedule does nothing" "build=false" "$(decide schedule v0.20.0 v0.20.0 abc abc)"
check "by hand always builds" "build=true" "$(decide workflow_dispatch v0.20.0 v0.20.0 abc abc)"

exit "$failed"
