#!/usr/bin/env bash
# Usage: sign-apk.sh <input.apk> <output.apk>
#
# Re-signs a Flutter release APK with the persistent Share Fountain key so
# every build has the SAME signature. Android refuses to update an installed
# app when the signature changes ("App not installed as package conflicts
# with an existing package"), so a stable key is what makes updates work.
#
# Reads secrets from the environment (never printed):
#   SF_KEYSTORE_B64       base64 of the PKCS12 keystore
#   SF_KEYSTORE_PASSWORD  keystore (and key) password
#   SF_KEY_ALIAS          key alias (default: sharefountain)
#
# Without a key the APK is copied unchanged (debug-signed) and the step
# output says SIGNED=false. Writes SIGNED and FINGERPRINT to $GITHUB_OUTPUT.
set -euo pipefail

in_apk="${1:?input apk required}"
out_apk="${2:?output apk required}"
gh_out="${GITHUB_OUTPUT:-/dev/null}"

if [ -z "${SF_KEYSTORE_B64:-}" ] || [ -z "${SF_KEYSTORE_PASSWORD:-}" ]; then
  cp "$in_apk" "$out_apk"
  {
    echo "SIGNED=false"
    echo "FINGERPRINT=none"
  } >> "$gh_out"
  echo "::warning::No release signing key configured. The APK is signed with a temporary debug key that CHANGES on every build, so Android will report a package conflict when updating. Run scripts/signing-share-fountain.sh create once."
  exit 0
fi

sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
[ -n "$sdk" ] || { echo "ANDROID_HOME is not set" >&2; exit 1; }
build_tools="$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n1)"
[ -x "$build_tools/apksigner" ] || { echo "apksigner not found in $build_tools" >&2; exit 1; }

keystore="${RUNNER_TEMP:-/tmp}/sf-release.p12"
aligned="${out_apk}.aligned"
trap 'rm -f "$keystore" "$aligned"' EXIT
umask 077
printf '%s' "$SF_KEYSTORE_B64" | base64 -d > "$keystore"

alias_name="${SF_KEY_ALIAS:-sharefountain}"

"$build_tools/zipalign" -f -p 4 "$in_apk" "$aligned"
"$build_tools/apksigner" sign \
  --ks "$keystore" \
  --ks-type PKCS12 \
  --ks-key-alias "$alias_name" \
  --ks-pass env:SF_KEYSTORE_PASSWORD \
  --key-pass env:SF_KEYSTORE_PASSWORD \
  --out "$out_apk" \
  "$aligned"

certs="$("$build_tools/apksigner" verify --print-certs "$out_apk")"
echo "$certs"
fingerprint="$(printf '%s\n' "$certs" | grep -m1 'certificate SHA-256 digest' | awk '{print $NF}')"
[ -n "$fingerprint" ] || { echo "Could not read the signing fingerprint" >&2; exit 1; }

{
  echo "SIGNED=true"
  echo "FINGERPRINT=$fingerprint"
} >> "$gh_out"
echo "Signed with persistent key. SHA-256 fingerprint: $fingerprint"
