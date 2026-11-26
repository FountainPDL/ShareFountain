#!/usr/bin/env bash
# Usage: finalize-dist.sh <platform-label> <note>
# Writes BUILD-INFO-<platform>.txt and SHA256SUMS-<platform>.txt next to the
# packaged artifacts in dist/. Runs on the CI runner.
set -euo pipefail

platform="${1:?platform label required}"
note="${2:-}"

cd "${GITHUB_WORKSPACE:-$(git rev-parse --show-toplevel)}"
[ -d dist ] || { echo "dist/ does not exist - nothing was packaged" >&2; exit 1; }

version="$(grep -m1 '^version:' app/pubspec.yaml | awk '{print $2}')"
info="dist/BUILD-INFO-${platform}.txt"
sums="dist/SHA256SUMS-${platform}.txt"
rm -f "$info" "$sums"

{
  echo "Share Fountain build"
  echo "Platform:  ${platform}"
  echo "Version:   ${version}"
  echo "Commit:    ${GITHUB_SHA:-unknown}"
  echo "Built at:  $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "Runner:    ${RUNNER_OS:-unknown} ${RUNNER_ARCH:-}"
  echo "Flutter:   $(flutter --version 2>/dev/null | head -n1 || echo unknown)"
  if [ -n "${GITHUB_SERVER_URL:-}" ] && [ -n "${GITHUB_RUN_ID:-}" ]; then
    echo "Run:       ${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"
  fi
  [ -n "$note" ] && echo "Note:      ${note}"
} > "$info"

hash_cmd="sha256sum"
command -v sha256sum >/dev/null 2>&1 || hash_cmd="shasum -a 256"

(
  cd dist
  for f in *; do
    case "$f" in
      BUILD-INFO-*|SHA256SUMS-*) continue ;;
    esac
    [ -f "$f" ] && $hash_cmd "$f"
  done
) > "$sums"

echo "== $info"; cat "$info"
echo "== $sums"; cat "$sums"
[ -s "$sums" ] || { echo "No artifacts were hashed - failing." >&2; exit 1; }
