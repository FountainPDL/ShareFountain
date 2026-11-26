#!/usr/bin/env bash
# Runs on the CI runner only. Generates any missing Flutter platform folders
# (android, ios, web, windows, macos, linux) into app/ using `flutter create`
# in a scratch directory, so hand-written files are never overwritten, then
# applies the Share Fountain display name. Safe to re-run.
set -euo pipefail

cd "$(dirname "$0")/../../app"

GEN="../.sf_platform_gen"
rm -rf "$GEN"
mkdir -p "$GEN"

flutter create --no-pub \
  --org com.fountainpdl \
  --project-name share_fountain \
  --platforms=android,ios,web,windows,macos,linux \
  "$GEN/share_fountain"

for d in android ios web windows macos linux; do
  if [ -d "$d" ]; then
    echo "kept existing $d/"
  else
    cp -R "$GEN/share_fountain/$d" "$d"
    echo "generated $d/"
  fi
done
rm -rf "$GEN"

# Replace a string in a file if the file exists (portable GNU/BSD sed).
patch_file() {
  local file="$1" expr="$2"
  if [ -f "$file" ]; then
    sed -i.bak "$expr" "$file"
    rm -f "$file.bak"
  fi
}

# Display name only; package ids and binary names stay unchanged.
patch_file android/app/src/main/AndroidManifest.xml \
  's/android:label="[^"]*"/android:label="Share Fountain"/'
patch_file web/index.html \
  's#<title>[^<]*</title>#<title>Share Fountain</title>#'
patch_file web/index.html \
  's#content="share_fountain"#content="Share Fountain"#'
patch_file web/manifest.json \
  's#"name": "share_fountain"#"name": "Share Fountain"#'
patch_file web/manifest.json \
  's#"short_name": "share_fountain"#"short_name": "Share Fountain"#'
patch_file windows/runner/main.cpp \
  's/L"share_fountain"/L"Share Fountain"/'
patch_file linux/runner/my_application.cc \
  's/"share_fountain"/"Share Fountain"/g'

echo "Platform folders ready."
