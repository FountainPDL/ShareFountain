#!/usr/bin/env bash
# Sets the app version everywhere in one go, then verifies.
#
# Usage: scripts/bump-version.sh X.Y.Z
#
# Updates: app/pubspec.yaml (X.Y.Z+1; CI replaces +N with the commit count),
# packages/*/pubspec.yaml, app/lib/config/app_version.dart, the README status
# line and the "Current version" line in docs/roadmap.md.
# You must add a "## X.Y.Z" section at the top of CHANGELOG.md yourself; the
# final check fails until it exists.
set -euo pipefail

new="${1:-}"
printf '%s' "$new" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' \
  || { echo "Usage: $0 X.Y.Z" >&2; exit 1; }

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

# Portable in-place edit (GNU and BSD sed).
edit() {
  local file="$1" expr="$2"
  sed -i.bak -E "$expr" "$file"
  rm -f "$file.bak"
}

edit app/pubspec.yaml "s/^version: .*/version: ${new}+1/"
for f in packages/*/pubspec.yaml; do
  edit "$f" "s/^version: .*/version: ${new}/"
done
edit app/lib/config/app_version.dart "s/(appVersion = ')[^']*(')/\\1${new}\\2/"
edit README.md "s/Status: v[0-9]+\\.[0-9]+\\.[0-9]+/Status: v${new}/"
edit docs/roadmap.md "s/(Current version: )[0-9]+\\.[0-9]+\\.[0-9]+/\\1${new}/"

echo "Updated all version instances to ${new}."
bash scripts/ci/check-version.sh
