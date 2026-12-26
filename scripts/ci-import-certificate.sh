#!/usr/bin/env bash
# CI only: imports the release certificate (base64 .p12 in $NOTCHPING_CERT_P12, password in
# $NOTCHPING_CERT_PASSWORD) into a temporary keychain that codesign can use. Prints the keychain path.
set -euo pipefail
KEYCHAIN="${RUNNER_TEMP:-$(mktemp -d)}/notchping-signing.keychain-db"
KEYCHAIN_PASSWORD=$(openssl rand -base64 24)
P12="$(mktemp -d)/release.p12"
trap 'rm -f "$P12"' EXIT
printf '%s' "$NOTCHPING_CERT_P12" | base64 --decode > "$P12"

security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security set-keychain-settings -lut 3600 "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security import "$P12" -f pkcs12 -k "$KEYCHAIN" -P "$NOTCHPING_CERT_PASSWORD" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null
# add it to the search list so codesign finds the identity by name
security list-keychains -d user -s "$KEYCHAIN" $(security list-keychains -d user | tr -d '"')
echo "$KEYCHAIN"
