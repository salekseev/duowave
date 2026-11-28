#!/usr/bin/env bash
# What the vendor workflow (.github/workflows/vendor.yml) has to do.
#
#   plan.sh tags <branch>   latest=, base=, version=, head=
#     latest: the highest upstream release tag vX.Y.Z (no pre-releases); fetch upstream's tags first.
#     base:   the newest release tag that is an ancestor of <branch>; none fails.
#   plan.sh decide          build=, reason=   from EVENT, LATEST, BASE, HEAD and PUBLISHED
#     PUBLISHED: the org.opencontainers.image.revision of the published <base version>-vendor image, empty if none.
#
# Design: salekseev/stacks, docs/superpowers/specs/2026-11-28-duowave-vendor-images-design.md §2.2.
set -euo pipefail

releases() {
  git tag -l 'v*' --sort=-version:refname | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' || true
}

tags() {
  local branch=$1 latest base="" tag
  latest=$(releases | head -n 1)
  if [ -z "$latest" ]; then
    echo "no upstream release tags: fetch them first" >&2
    exit 1
  fi
  for tag in $(releases); do
    if git merge-base --is-ancestor "$tag" "$branch"; then
      base=$tag
      break
    fi
  done
  if [ -z "$base" ]; then
    echo "no upstream release is an ancestor of $branch" >&2
    exit 1
  fi
  echo "latest=$latest"
  echo "base=$base"
  echo "version=${latest#v}"
  echo "head=$(git rev-parse "$branch")"
}

decide() {
  : "${EVENT:?}" "${LATEST:?}" "${BASE:?}" "${HEAD:?}"
  local published=${PUBLISHED:-} reason
  if [ "$LATEST" != "$BASE" ]; then
    reason="upstream released $LATEST; vendor is on $BASE"
  elif [ -z "$published" ]; then
    reason="no ${BASE#v}-vendor image is published"
  elif [ "$published" != "$HEAD" ]; then
    reason="vendor is at $HEAD, the image was built from $published"
  elif [ "$EVENT" = workflow_dispatch ]; then
    reason="started by hand"
  else
    echo "build=false"
    echo "reason=${BASE#v}-vendor is up to date with $HEAD"
    return
  fi
  echo "build=true"
  echo "reason=$reason"
}

case "${1:-}" in
  tags) tags "${2:?usage: plan.sh tags <branch>}" ;;
  decide) decide ;;
  *)
    echo "usage: plan.sh tags <branch> | plan.sh decide" >&2
    exit 2
    ;;
esac
