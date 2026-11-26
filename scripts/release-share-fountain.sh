#!/usr/bin/env bash
# Triggers the Release workflow (builds everything on GitHub, then creates a
# GitHub Release). Signing credentials are never handled on this device.
#
# Usage: release-share-fountain.sh <version> [--publish] [--stable]
#   Default: draft + pre-release. --publish makes it non-draft.
#   --stable removes the pre-release flag.
set -euo pipefail
# shellcheck source=lib/common.sh
. "$(dirname "$0")/lib/common.sh"

version="${1:-}"
[ -n "$version" ] || sf_die "Usage: $0 <version> [--publish] [--stable]"
shift
draft=true; pre=true
while [ $# -gt 0 ]; do
  case "$1" in
    --publish) draft=false; shift ;;
    --stable) pre=false; shift ;;
    *) sf_die "Unknown option: $1" ;;
  esac
done

printf '%s' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$' \
  || sf_die "Version must look like 1.2.3"

sf_require_cmd git "Install with: pkg install git"
sf_enter_repo
sf_require_gh

pub="$(sf_app_version)"
[ "${pub%%+*}" = "$version" ] \
  || sf_die "app/pubspec.yaml version is '$pub' but you asked for '$version'. Update pubspec.yaml, commit and push first."

[ -z "$(git status --porcelain)" ] || sf_die "Uncommitted changes. Commit and push before releasing."
branch="$(git rev-parse --abbrev-ref HEAD)"
git fetch origin "$branch" >/dev/null 2>&1 || sf_die "Could not fetch origin/$branch."
[ "$(git rev-parse HEAD)" = "$(git rev-parse "origin/$branch")" ] \
  || sf_die "Local $branch is not in sync with origin. Push (or pull) first."

if gh release view "v$version" --repo "$SF_REPO_SLUG" >/dev/null 2>&1; then
  sf_die "Release v$version already exists."
fi

sf_info "Starting release v$version (draft=$draft, prerelease=$pre) from $branch"
gh workflow run release.yml --repo "$SF_REPO_SLUG" --ref "$branch" \
  -f "version=$version" -f "draft=$draft" -f "prerelease=$pre"

sleep 6
gh run list --repo "$SF_REPO_SLUG" --workflow release.yml --limit 1
sf_info "Monitor with: scripts/monitor-share-fountain.sh release.yml"
