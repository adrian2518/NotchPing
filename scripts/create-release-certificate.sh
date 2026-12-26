#!/usr/bin/env bash
# Creates a self-signed code signing certificate for releases and stores it as GitHub Actions secrets
# of the `release` environment (create it first, limited to `v*` tags: see CONTRIBUTING.md).
#
# Every release signed with the same certificate keeps the same code identity, so macOS keeps the
# Accessibility and Full Disk Access permissions across updates. It does NOT replace notarization: users still
# confirm the first launch in System Settings → Privacy & Security.
#
# Run once per repository. Keep the backup it writes (e.g. in a password manager): losing it means the next
# release has a new identity and users must grant the permissions again.
#
#   usage: scripts/create-release-certificate.sh [owner/repo]
set -euo pipefail

REPO="${1:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}"
NAME="NotchPing Release"
OUT="$HOME/.notchping-release"
mkdir -p "$OUT" && chmod 700 "$OUT"
if [ -e "$OUT/release.p12" ]; then
    echo "$OUT/release.p12 already exists; refusing to overwrite it." >&2
    exit 1
fi

umask 077
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
CNF

openssl req -new -x509 -newkey rsa:3072 -nodes -days 3650 -sha256 \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" -config "$WORK/cert.cnf" 2>/dev/null
PASSWORD=$(openssl rand -base64 32 | tr -d '\n')
openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" -name "$NAME" \
    -passout "pass:$PASSWORD" -out "$OUT/release.p12"
printf '%s' "$PASSWORD" > "$OUT/release.p12.password"
cp "$WORK/cert.pem" "$OUT/release-cert.pem"

base64 -i "$OUT/release.p12" | gh secret set NOTCHPING_CERT_P12 --repo "$REPO" --env release
gh secret set NOTCHPING_CERT_PASSWORD --repo "$REPO" --env release < "$OUT/release.p12.password"
gh variable set NOTCHPING_SIGN_IDENTITY --repo "$REPO" --body "$NAME"

echo "Certificate \"$NAME\" created (SHA-1 $(openssl x509 -in "$OUT/release-cert.pem" -noout -fingerprint -sha1 | cut -d= -f2))."
echo "Secrets NOTCHPING_CERT_P12 / NOTCHPING_CERT_PASSWORD set on $REPO."
echo "Backup: $OUT (keep it somewhere safe, then you may delete it from this Mac)."
