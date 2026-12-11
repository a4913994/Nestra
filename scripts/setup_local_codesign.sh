#!/usr/bin/env bash
set -euo pipefail

# Creates a persistent self-signed local code signing certificate ("NestClean Local Dev")
# in your macOS login keychain so TCC privacy permissions (Photo Library, etc.) survive rebuilds.

CERT_NAME="NestClean Local Dev"

if security find-identity -v -p codesigning 2>/dev/null | grep -q "$CERT_NAME"; then
  echo "Certificate '$CERT_NAME' already exists in your keychain."
  exit 0
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

cat > "$TMP_DIR/cert.cnf" <<EOF
[ req ]
default_bits       = 2048
distinguished_name = dn
prompt             = no
x509_extensions    = codesign_ext

[ dn ]
CN = $CERT_NAME

[ codesign_ext ]
keyUsage               = critical, digitalSignature
extendedKeyUsage       = critical, codeSigning
basicConstraints       = critical, CA:false
EOF

openssl req -x509 -newkey rsa:2048 -nodes \
  -keyout "$TMP_DIR/key.pem" \
  -out "$TMP_DIR/cert.pem" \
  -days 3650 \
  -config "$TMP_DIR/cert.cnf" >/dev/null 2>&1

openssl pkcs12 -export \
  -inkey "$TMP_DIR/key.pem" \
  -in "$TMP_DIR/cert.pem" \
  -out "$TMP_DIR/dev.p12" \
  -passout pass:nestclean-local >/dev/null 2>&1

LOGIN_KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
security import "$TMP_DIR/dev.p12" -k "$LOGIN_KEYCHAIN" -P nestclean-local -T /usr/bin/codesign
security add-trusted-cert -p codeSign -k "$LOGIN_KEYCHAIN" "$TMP_DIR/cert.pem"

echo "Created & trusted '$CERT_NAME'. Re-run ./scripts/release.sh so TCC permissions persist across rebuilds!"
