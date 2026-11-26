#!/usr/bin/env bash
# Shows GitHub Actions status, failed logs, artifacts and releases.
#
# Usage: monitor-share-fountain.sh [workflow-file] [--logs]
#   e.g. monitor-share-fountain.sh build-android.yml --logs
set -euo pipefail
# shellcheck source=lib/common.sh
. "$(dirname "$0")/lib/common.sh"

wf=""; logs=0
while [ $# -gt 0 ]; do
  case "$1" in
    --logs) logs=1; shift ;;
    *.yml) wf="$1"; shift ;;
    *) sf_die "Unknown argument: $1" ;;
  esac
done

sf_require_cmd git "Install with: pkg install git"
sf_enter_repo
sf_require_gh

sf_info "Recent runs:"
if [ -n "$wf" ]; then
  gh run list --repo "$SF_REPO_SLUG" --workflow "$wf" --limit 5
else
  gh run list --repo "$SF_REPO_SLUG" --limit 8
fi

if [ -n "$wf" ]; then
  latest="$(gh run list --repo "$SF_REPO_SLUG" --workflow "$wf" --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null || true)"
else
  latest="$(gh run list --repo "$SF_REPO_SLUG" --limit 1 --json databaseId --jq '.[0].databaseId' 2>/dev/null || true)"
fi

if [ -n "${latest:-}" ] && [ "$latest" != "null" ]; then
  echo
  sf_info "Latest run #$latest:"
  gh run view "$latest" --repo "$SF_REPO_SLUG"
  conclusion="$(gh run view "$latest" --repo "$SF_REPO_SLUG" --json conclusion --jq '.conclusion' 2>/dev/null || true)"

  if [ "$conclusion" = "failure" ] || [ "$logs" -eq 1 ]; then
    echo
    sf_info "Last 80 lines of failed step logs:"
    gh run view "$latest" --repo "$SF_REPO_SLUG" --log-failed 2>/dev/null | tail -n 80 \
      || sf_warn "No failed-step logs available."
  fi

  echo
  sf_info "Artifacts of run #$latest:"
  gh api "repos/$SF_REPO_SLUG/actions/runs/$latest/artifacts" \
    --jq '.artifacts[] | "  \(.name)  (\(.size_in_bytes) bytes)"' 2>/dev/null \
    || sf_warn "Could not list artifacts."
  sf_info "Download with: scripts/download-share-fountain.sh <platform> --run $latest"
else
  sf_info "No runs yet. Start one with: scripts/build-share-fountain.sh tests"
fi

echo
sf_info "Latest releases:"
gh release list --repo "$SF_REPO_SLUG" --limit 3 2>/dev/null || sf_info "  (none)"
