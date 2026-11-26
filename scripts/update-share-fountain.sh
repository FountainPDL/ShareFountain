#!/usr/bin/env bash
# Safe repository updates from Termux. Never overwrites uncommitted work
# silently.
#
# Usage:
#   update-share-fountain.sh status
#   update-share-fountain.sh pull
#   update-share-fountain.sh apply-zip <file.zip> [--commit "message"] [--push]
#   update-share-fountain.sh commit "message" [--push]
#   update-share-fountain.sh push
set -euo pipefail
# shellcheck source=lib/common.sh
. "$(dirname "$0")/lib/common.sh"

sf_require_cmd git "Install with: pkg install git"
sf_enter_repo

is_dirty() { [ -n "$(git status --porcelain)" ]; }

show_status() {
  sf_info "Repository: $SF_ROOT"
  sf_info "Branch: $(git rev-parse --abbrev-ref HEAD)"
  if is_dirty; then
    sf_warn "Uncommitted changes:"
    git status --short
  else
    sf_info "Working tree clean."
  fi
}

do_push() {
  sf_info "Pushing..."
  git push -u origin "$(git rev-parse --abbrev-ref HEAD)"
  sf_info "Done. Builds and tests: $(sf_actions_url)"
}

do_commit() {
  local message="$1"
  is_dirty || { sf_info "Nothing to commit."; return 0; }
  git add -A
  git commit -m "$message"
}

cmd="${1:-status}"
shift || true

case "$cmd" in
  status)
    show_status
    ;;
  pull)
    is_dirty && sf_die "You have uncommitted changes. Commit or stash them first (use: commit \"message\")."
    git pull --ff-only
    show_status
    ;;
  apply-zip)
    zip="${1:-}"; shift || true
    [ -n "$zip" ] && [ -f "$zip" ] || sf_die "Usage: apply-zip <file.zip> [--commit \"msg\"] [--push]"
    sf_require_cmd unzip "Install with: pkg install unzip"
    is_dirty && sf_die "Uncommitted changes present. Commit them first so this update cannot overwrite them."
    unzip -tq "$zip" >/dev/null || sf_die "ZIP failed its integrity test."

    backup_dir="$HOME/.share-fountain-backups"
    mkdir -p "$backup_dir"
    backup="$backup_dir/pre-update-$(date +%Y%m%d-%H%M%S).tar.gz"
    existing=()
    while IFS= read -r f; do
      case "$f" in */) continue ;; esac
      case "$f" in /*|*..*) sf_die "Unsafe path in ZIP: $f" ;; esac
      [ -f "$f" ] && existing+=("$f")
    done < <(unzip -Z1 "$zip")
    if [ "${#existing[@]}" -gt 0 ]; then
      tar -czf "$backup" "${existing[@]}"
      sf_info "Backed up ${#existing[@]} existing file(s) to $backup"
    fi
    unzip -oq "$zip"
    sf_info "Applied $zip. Changed files:"
    git status --short

    message=""; push=0
    while [ $# -gt 0 ]; do
      case "$1" in
        --commit) message="${2:?--commit needs a message}"; shift 2 ;;
        --push) push=1; shift ;;
        *) sf_die "Unknown option: $1" ;;
      esac
    done
    [ -n "$message" ] && do_commit "$message"
    [ "$push" -eq 1 ] && do_push
    ;;
  commit)
    message="${1:?Usage: commit \"message\" [--push]}"; shift || true
    do_commit "$message"
    [ "${1:-}" = "--push" ] && do_push
    ;;
  push)
    is_dirty && sf_warn "Uncommitted changes are NOT included in the push."
    do_push
    ;;
  *)
    sf_die "Unknown command '$cmd'. Use: status | pull | apply-zip | commit | push"
    ;;
esac
