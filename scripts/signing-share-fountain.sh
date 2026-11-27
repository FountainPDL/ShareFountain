#!/usr/bin/env bash
# One-time setup of the persistent Android signing key.
#
# Why: Android only installs an update over an existing app when both builds
# are signed with the SAME key. GitHub runners create a new throwaway debug
# key on every run, which causes "App not installed - package conflicts with
# an existing package". This script creates one key, stores it as GitHub
# repository secrets, and keeps a local copy you MUST back up.
#
# Needs: pkg install openssl-tool gh   (no Java required)
#
# Usage:
#   signing-share-fountain.sh create [--force]
#   signing-share-fountain.sh status
set -euo pipefail
# shellcheck source=lib/common.sh
. "$(dirname "$0")/lib/common.sh"

KEY_DIR="${SF_KEY_DIR:-$HOME/.share-fountain-signing}"
P12="$KEY_DIR/share-fountain-release.p12"
PASS_FILE="$KEY_DIR/password.txt"
ALIAS_NAME="sharefountain"

cmd="${1:-status}"
shift || true

fingerprint() {
  local pass
  pass="$(cat "$PASS_FILE")"
  SF_PW="$pass" openssl pkcs12 -in "$P12" -passin env:SF_PW -nokeys 2>/dev/null \
    | openssl x509 -noout -fingerprint -sha256 | sed 's/^.*=//'
}

case "$cmd" in
  create)
    force=0
    [ "${1:-}" = "--force" ] && force=1
    sf_require_cmd openssl "Install with: pkg install openssl-tool"
    sf_require_gh

    if [ -f "$P12" ] && [ "$force" -ne 1 ]; then
      sf_die "A key already exists at $P12. Replacing it breaks updates for everyone who installed your app. Use --force only if you really mean it."
    fi

    umask 077
    mkdir -p "$KEY_DIR"
    chmod 700 "$KEY_DIR"

    password="$(openssl rand -base64 33 | tr -d '/+=\n' | cut -c1-32)"
    work="$KEY_DIR/work"
    mkdir -p "$work"
    trap 'rm -rf "$KEY_DIR/work"' EXIT

    openssl req -x509 -newkey rsa:3072 -sha256 -days 10950 -nodes \
      -subj "/CN=Share Fountain/O=FountainPDL" \
      -keyout "$work/key.pem" -out "$work/cert.pem" 2>/dev/null
    SF_PW="$password" openssl pkcs12 -export \
      -inkey "$work/key.pem" -in "$work/cert.pem" \
      -name "$ALIAS_NAME" -out "$P12" -passout env:SF_PW
    printf '%s' "$password" > "$PASS_FILE"
    chmod 600 "$P12" "$PASS_FILE"

    sf_info "Uploading signing secrets to $SF_REPO_SLUG (values are not printed)..."
    base64 -w0 "$P12" 2>/dev/null | gh secret set SF_KEYSTORE_B64 --repo "$SF_REPO_SLUG" \
      || base64 "$P12" | tr -d '\n' | gh secret set SF_KEYSTORE_B64 --repo "$SF_REPO_SLUG"
    printf '%s' "$password" | gh secret set SF_KEYSTORE_PASSWORD --repo "$SF_REPO_SLUG"
    printf '%s' "$ALIAS_NAME" | gh secret set SF_KEY_ALIAS --repo "$SF_REPO_SLUG"

    sf_info "Done. Certificate SHA-256: $(fingerprint)"
    echo
    sf_info "IMPORTANT - back up these two files somewhere safe and private"
    sf_info "(password manager, encrypted cloud storage). If you lose them you can"
    sf_info "never publish an update that installs over this app:"
    sf_info "  $P12"
    sf_info "  $PASS_FILE"
    sf_info "Never commit them or put them in a public folder."
    echo
    sf_info "Next: scripts/build-share-fountain.sh android --watch"
    sf_info "If an older build is installed, uninstall it ONCE (it used a different key)."
    ;;
  status)
    sf_require_gh
    sf_info "Repository secrets (names only):"
    gh secret list --repo "$SF_REPO_SLUG" | grep -E 'SF_KEY' || sf_warn "No SF_KEY* secrets found. Run: $0 create"
    if [ -f "$P12" ]; then
      if command -v openssl >/dev/null 2>&1; then
        sf_info "Local key present. Certificate SHA-256: $(fingerprint)"
      else
        sf_info "Local key present at $P12"
      fi
    else
      sf_warn "No local key copy at $P12 (fine if you created it on another device)."
    fi
    ;;
  *)
    sf_die "Usage: $0 create [--force] | status"
    ;;
esac
