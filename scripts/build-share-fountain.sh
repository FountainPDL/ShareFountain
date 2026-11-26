#!/usr/bin/env bash
# Triggers GitHub Actions builds. Nothing is compiled on this device.
#
# Usage: build-share-fountain.sh <target> [--ref BRANCH] [--watch]
#   target: tests | android | web | windows | linux | macos | all
set -euo pipefail
# shellcheck source=lib/common.sh
. "$(dirname "$0")/lib/common.sh"

target="${1:-}"
[ -n "$target" ] || sf_die "Usage: $0 <tests|android|web|windows|linux|macos|all> [--ref BRANCH] [--watch]"
shift

ref=""; watch=0
while [ $# -gt 0 ]; do
  case "$1" in
    --ref) ref="${2:?--ref needs a branch}"; shift 2 ;;
    --watch) watch=1; shift ;;
    *) sf_die "Unknown option: $1" ;;
  esac
done

case "$target" in
  tests) wf="tests.yml" ;;
  android) wf="build-android.yml" ;;
  web) wf="build-web.yml" ;;
  windows) wf="build-windows.yml" ;;
  linux) wf="build-linux.yml" ;;
  macos) wf="build-macos.yml" ;;
  all) wf="build-all.yml" ;;
  *) sf_die "Unknown target '$target'." ;;
esac

sf_require_cmd git "Install with: pkg install git"
sf_enter_repo
sf_require_gh

if [ -z "$ref" ]; then
  ref="$(git rev-parse --abbrev-ref HEAD)"
fi

# The workflow runs the code that is on GitHub, not what is on this phone.
git fetch origin "$ref" >/dev/null 2>&1 || sf_warn "Could not fetch origin/$ref - has it been pushed?"
if [ -n "$(git status --porcelain)" ]; then
  sf_warn "You have uncommitted changes; the build will NOT include them."
fi
if [ "$(git rev-parse HEAD 2>/dev/null)" != "$(git rev-parse "origin/$ref" 2>/dev/null || echo none)" ]; then
  sf_warn "Local HEAD differs from origin/$ref; the build uses what is on GitHub."
fi

sf_info "Triggering $wf on $ref"
gh workflow run "$wf" --repo "$SF_REPO_SLUG" --ref "$ref"

sf_info "Waiting for the run to appear..."
sleep 6
run_json="$(gh run list --repo "$SF_REPO_SLUG" --workflow "$wf" --branch "$ref" --limit 1 \
  --json databaseId,status,url 2>/dev/null || true)"
run_id="$(printf '%s' "$run_json" | grep -o '"databaseId":[0-9]*' | head -n1 | cut -d: -f2 || true)"
run_url="$(printf '%s' "$run_json" | grep -o '"url":"[^"]*"' | head -n1 | cut -d'"' -f4 || true)"

if [ -n "$run_url" ]; then
  sf_info "Run: $run_url"
else
  sf_info "Run list: $(sf_actions_url)"
fi

if [ "$watch" -eq 1 ] && [ -n "$run_id" ]; then
  gh run watch "$run_id" --repo "$SF_REPO_SLUG" --exit-status || sf_die "The run failed. Use monitor-share-fountain.sh --logs"
else
  sf_info "Check progress: scripts/monitor-share-fountain.sh"
fi
