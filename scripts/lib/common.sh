#!/usr/bin/env bash
# Shared helpers for the Share Fountain Termux scripts.
# Source this file; do not run it directly.

SF_REPO_URL="${SF_REPO_URL:-https://github.com/FountainPDL/ShareFountain.git}"
SF_REPO_SLUG="${SF_REPO_SLUG:-FountainPDL/ShareFountain}"
SF_WORKDIR="${SF_WORKDIR:-$HOME/ShareFountain}"

sf_info() { printf '[ShareFountain] %s\n' "$*"; }
sf_warn() { printf '[ShareFountain] WARNING: %s\n' "$*" >&2; }
sf_die() { printf '[ShareFountain] ERROR: %s\n' "$*" >&2; exit 1; }

sf_is_termux() {
  case "${PREFIX:-}" in
    *com.termux*) return 0 ;;
  esac
  return 1
}

sf_require_cmd() {
  command -v "$1" >/dev/null 2>&1 || sf_die "'$1' is required. $2"
}

# Find the repository: current directory if inside it, otherwise SF_WORKDIR.
sf_enter_repo() {
  if git rev-parse --show-toplevel >/dev/null 2>&1 \
    && [ -f "$(git rev-parse --show-toplevel)/app/pubspec.yaml" ]; then
    cd "$(git rev-parse --show-toplevel)" || exit 1
  elif [ -d "$SF_WORKDIR/.git" ]; then
    cd "$SF_WORKDIR" || exit 1
  else
    sf_die "Repository not found at $SF_WORKDIR. Run setup-share-fountain.sh first."
  fi
  SF_ROOT="$(pwd)"
}

sf_require_gh() {
  sf_require_cmd gh "Install GitHub CLI in Termux with: pkg install gh"
  gh auth status >/dev/null 2>&1 \
    || sf_die "GitHub CLI is not logged in. Run: gh auth login"
}

sf_gh_repo_args() {
  # Always target the configured repo explicitly.
  printf '%s' "--repo $SF_REPO_SLUG"
}

# Android Downloads folder (needs `termux-setup-storage` once).
sf_downloads_dir() {
  local d
  for d in "$HOME/storage/downloads" /storage/emulated/0/Download "$HOME/Downloads"; do
    if [ -d "$d" ] && [ -w "$d" ]; then
      printf '%s' "$d"
      return 0
    fi
  done
  return 1
}

sf_actions_url() { printf 'https://github.com/%s/actions' "$SF_REPO_SLUG"; }

sf_sha256_cmd() {
  if command -v sha256sum >/dev/null 2>&1; then
    echo "sha256sum"
  else
    echo "shasum -a 256"
  fi
}

sf_app_version() {
  grep -m1 '^version:' "$SF_ROOT/app/pubspec.yaml" | awk '{print $2}'
}
