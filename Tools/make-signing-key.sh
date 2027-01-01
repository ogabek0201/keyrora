#!/bin/bash
# Создаёт самоподписанный ключ в .signing/ (в git не попадает).
# С ним macOS узнаёт Keyrora после пересборки, и разрешения не слетают.
# Системная связка ключей и настройки доверия не меняются.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -e .signing ] && { echo ".signing уже есть"; exit 1; }
umask 077
mkdir .signing && cd .signing
openssl rand -hex 24 > password
P=$(cat password)
cat > c.cnf <<C
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=Keyrora Local Signing
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
C
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config c.cnf -keyout k.pem -out c.pem 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey k.pem -in c.pem -out k.p12 -passout "pass:$P"
security create-keychain -p "$P" "$PWD/keyrora.keychain-db"
security set-keychain-settings "$PWD/keyrora.keychain-db"
security import k.p12 -k "$PWD/keyrora.keychain-db" -P "$P" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$P" "$PWD/keyrora.keychain-db" >/dev/null
/usr/bin/openssl x509 -in c.pem -noout -fingerprint -sha1 | sed 's/.*=//; s/://g' > sha1
rm -f k.pem k.p12 c.pem c.cnf
echo "Ключ готов: $PWD"
