#!/bin/bash
# One-time: creates a self-signed code signing certificate "Peek Local Signing" in the login
# keychain and trusts it for code signing. Builds signed with it keep the Accessibility
# permission across updates. macOS asks for your password to change trust settings.
set -euo pipefail

NAME="Peek Local Signing"
if security find-identity -v -p codesigning | grep -q "\"$NAME\""; then
    echo "\"$NAME\" already exists and is trusted."
    exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/cert.cnf" <<CNF
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=$NAME
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
CNF

# System LibreSSL produces PKCS#12 files the macOS keychain can import.
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf" 2>/dev/null
/usr/bin/openssl pkcs12 -export -name "$NAME" -passout pass:peek \
    -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/id.p12"

KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
security import "$TMP/id.p12" -k "$KEYCHAIN" -P peek -T /usr/bin/codesign
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$TMP/cert.pem"

security find-identity -v -p codesigning | grep "\"$NAME\"" && echo "Done. Rebuild Peek to use it."
