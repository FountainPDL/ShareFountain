#!/usr/bin/env bash
# Downloads build artifacts or release assets to Android Downloads.
#
# Usage:
#   download-share-fountain.sh <android|web|windows|linux|macos> [--run ID]
#   download-share-fountain.sh --release vX.Y.Z
# Without --run the latest successful run of that platform's workflow is used.
set -euo pipefail
# shellcheck source=lib/common.sh
. "$(dirname "$0")/lib/common.sh"

platform=""; run_id=""; release=""
while [ $# -gt 0 ]; do
  case "$1" in
    --run) run_id="${2:?--run needs an id}"; shift 2 ;;
    --release) release="${2:?--release needs a tag}"; shift 2 ;;
    android|web|windows|linux|macos) platform="$1"; shift ;;
    *) sf_die "Unknown argument: $1" ;;
  esac
done
[ -n "$platform" ] || [ -n "$release" ] || sf_die "Usage: $0 <android|web|windows|linux|macos> [--run ID]  |  --release TAG"

sf_require_cmd git "Install with: pkg install git"
sf_enter_repo
sf_require_gh

if base="$(sf_downloads_dir)"; then
  :
else
  sf_warn "Android Downloads is not accessible. Run 'termux-setup-storage' once and allow access."
  base="$HOME"
fi
dest="$base/ShareFountain"
mkdir -p "$dest"

if [ -n "$release" ]; then
  out="$dest/$release"
  mkdir -p "$out"
  sf_info "Downloading release $release..."
  gh release download "$release" --repo "$SF_REPO_SLUG" --dir "$out" --clobber
else
  case "$platform" in
    android) wf="build-android.yml"; art="Share-Fountain-Android" ;;
    web) wf="build-web.yml"; art="Share-Fountain-Web" ;;
    windows) wf="build-windows.yml"; art="Share-Fountain-Windows" ;;
    linux) wf="build-linux.yml"; art="Share-Fountain-Linux" ;;
    macos) wf="build-macos.yml"; art="Share-Fountain-macOS" ;;
  esac
  if [ -z "$run_id" ]; then
    run_id="$(gh run list --repo "$SF_REPO_SLUG" --workflow "$wf" --status success --limit 1 \
      --json databaseId --jq '.[0].databaseId' 2>/dev/null || true)"
    { [ -n "$run_id" ] && [ "$run_id" != "null" ]; } \
      || sf_die "No successful $wf run found. Trigger one: scripts/build-share-fountain.sh $platform"
  fi
  out="$dest/$platform-run$run_id"
  mkdir -p "$out"
  sf_info "Downloading artifact '$art' from run #$run_id..."
  gh run download "$run_id" --repo "$SF_REPO_SLUG" --name "$art" --dir "$out"
fi

sf_info "Saved to: $out"

# Verify checksums when a checksum file is present.
sums="$(find "$out" -maxdepth 1 -name 'SHA256SUMS*.txt' | head -n1 || true)"
if [ -n "$sums" ]; then
  sf_info "Verifying SHA-256 checksums..."
  hash_cmd="$(sf_sha256_cmd)"
  ( cd "$out" && $hash_cmd -c "$(basename "$sums")" ) \
    || sf_die "Checksum verification FAILED. Do not install these files."
else
  sf_warn "No checksum file found; files were not verified."
fi

ls -l "$out"
if [ "${platform:-}" = "android" ]; then
  sf_info "Install by opening the .apk from your Downloads/ShareFountain folder."
  sf_info "The release APK is signed with the Android debug key (see BUILD-INFO)."
fi
