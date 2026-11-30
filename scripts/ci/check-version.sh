#!/usr/bin/env bash
# Fails if any instance of the app version disagrees.
#
# Checked: app/pubspec.yaml, packages/*/pubspec.yaml,
# app/lib/config/app_version.dart, CHANGELOG.md (first "## X.Y.Z" heading),
# README.md status line, docs/roadmap.md "Current version" line.
# The UI reads app_version.dart, so no version text is hard-coded elsewhere.
set -euo pipefail

root="${GITHUB_WORKSPACE:-$(cd "$(dirname "$0")/../.." && pwd)}"
cd "$root"

fail=0
expected="$(grep -m1 '^version:' app/pubspec.yaml | awk '{print $2}')"
expected="${expected%%+*}"
printf '%s' "$expected" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' \
  || { echo "app/pubspec.yaml version '$expected' is not X.Y.Z" >&2; exit 1; }

check() {
  local label="$1" actual="$2"
  if [ -z "$actual" ]; then actual="(missing)"; fi
  if [ "$actual" = "$expected" ]; then
    printf '  ok   %-34s %s\n' "$label" "$actual"
  else
    printf '  FAIL %-34s found "%s", expected "%s"\n' "$label" "$actual" "$expected" >&2
    fail=1
  fi
}

echo "App version (app/pubspec.yaml): $expected"
for f in packages/*/pubspec.yaml; do
  v="$(grep -m1 '^version:' "$f" | awk '{print $2}')"
  check "$f" "${v%%+*}"
done

const="$(grep -m1 'appVersion' app/lib/config/app_version.dart | sed -E "s/.*'([^']*)'.*/\\1/" || true)"
check "app/lib/config/app_version.dart" "$const"

changelog="$(grep -m1 '^## ' CHANGELOG.md | sed -E 's/^## +//; s/ .*//' || true)"
check "CHANGELOG.md (first heading)" "$changelog"

readme="$(grep -m1 'Status: v' README.md | sed -E 's/.*Status: v([0-9]+\.[0-9]+\.[0-9]+).*/\1/' || true)"
check "README.md (status line)" "$readme"

roadmap="$(grep -m1 'Current version:' docs/roadmap.md | sed -E 's/.*Current version: *([0-9]+\.[0-9]+\.[0-9]+).*/\1/' || true)"
check "docs/roadmap.md (current version)" "$roadmap"

# No hard-coded version text in UI code: it must come from appVersion.
if grep -rnE "Version [0-9]+\.[0-9]+\.[0-9]+" app/lib --include='*.dart' | grep -v 'app_version.dart'; then
  echo "  FAIL hard-coded version text in app/lib (use appVersion)" >&2
  fail=1
fi

if [ "$fail" -ne 0 ]; then
  echo "Version check FAILED. Run scripts/bump-version.sh $expected to sync." >&2
  exit 1
fi
echo "All version instances agree on $expected."
