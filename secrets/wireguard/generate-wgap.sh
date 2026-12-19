#!/usr/bin/env nix
#!nix shell --inputs-from . nixpkgs#openssl nixpkgs#coreutils nixpkgs#sops --command bash
# shellcheck shell=bash

set -euo pipefail
umask 077

pushd "$(dirname "$0")" || exit

name="$1"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

openssl genpkey -algorithm ED25519 -out "$tmp/key.pem"
openssl pkey -in "$tmp/key.pem" -outform DER -out "$tmp/priv.der"
openssl pkey -in "$tmp/key.pem" -pubout -outform DER -out "$tmp/pub.der"

priv="$(tail -c 32 "$tmp/priv.der" | base64 -w0)"
pub="$(tail -c 32 "$tmp/pub.der" | base64 -w0)"

printf '%s\n' "$pub" > "$name.wgap.public"

cat > "wgap.toml.$name.secret" <<EOF
[local]
peering_privkey = "$priv"
EOF
chmod 0600 "wgap.toml.$name.secret"

sops encrypt --in-place "wgap.toml.$name.secret"

popd || exit
