#!/bin/sh
set -eu
umask 077
base=${1:-/secrets}
target="$base/internal"
mkdir -p "$base"
if [ ! -d "$target" ]; then
  tmp=$(mktemp -d "$base/.internal.XXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  openssl req -x509 -newkey rsa:3072 -nodes -sha256 -days 3650 -subj '/CN=NeuVector Internal CA' -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign,cRLSign' -keyout "$tmp/ca.key" -out "$tmp/ca.cert"
  openssl req -new -newkey rsa:2048 -nodes -subj '/CN=Neuvector' -keyout "$tmp/cert.key" -out "$tmp/cert.csr"
  printf '%s\n' 'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature,keyEncipherment,dataEncipherment' 'extendedKeyUsage=serverAuth,clientAuth' 'subjectAltName=DNS:Neuvector' > "$tmp/extensions"
  openssl x509 -req -sha256 -in "$tmp/cert.csr" -CA "$tmp/ca.cert" -CAkey "$tmp/ca.key" -CAcreateserial -out "$tmp/cert.pem" -days 825 -extfile "$tmp/extensions"
  rm -f "$tmp/cert.csr" "$tmp/extensions" "$tmp/ca.srl"
  mv "$tmp" "$target"
  trap - EXIT
fi
for f in ca.cert cert.pem cert.key; do
  test -s "$target/$f" || { echo "Incomplete TLS material: $f; restore original files." >&2; exit 1; }
done
openssl verify -purpose sslserver -CAfile "$target/ca.cert" "$target/cert.pem"
openssl verify -purpose sslclient -CAfile "$target/ca.cert" "$target/cert.pem"
openssl x509 -checkend 0 -noout -in "$target/cert.pem"
test "$(openssl x509 -in "$target/cert.pem" -pubkey -noout)" = "$(openssl pkey -in "$target/cert.key" -pubout)"
echo 'Internal TLS material validated.'
