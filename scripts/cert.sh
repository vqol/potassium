#!/bin/bash
# Makes one signing certificate for this Mac, the first time only.
# It lives in your login keychain and signs nothing but potassium. Because the
# signature stays the same, macOS remembers your permissions between updates.
set -euo pipefail
name="potassium local signing"

if security find-certificate -c "$name" >/dev/null 2>&1; then exit 0; fi

keychain=$(security login-keychain | sed -e 's/^[[:space:]]*"//' -e 's/"$//')
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
chmod 700 "$work"

cat > "$work/conf" <<CONF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $name
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONF

pass=$(/usr/bin/openssl rand -hex 24)
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$work/conf" -keyout "$work/key" -out "$work/crt" 2>/dev/null
/usr/bin/openssl pkcs12 -export -name "$name" -inkey "$work/key" -in "$work/crt" -out "$work/p12" -passout "pass:$pass"
security import "$work/p12" -f pkcs12 -k "$keychain" -P "$pass" -T /usr/bin/codesign >/dev/null
echo "made a signing certificate: $name"
