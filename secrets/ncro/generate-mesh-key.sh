#!/usr/bin/env nix
#!nix shell --inputs-from . nixpkgs#openssl nixpkgs#coreutils nixpkgs#sops --command bash
# shellcheck shell=bash

set -euo pipefail
umask 077

host="${1:?usage: $0 <hostname>}"
script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

openssl genpkey -algorithm ED25519 -out "$tmp/key.pem"
openssl pkey -in "$tmp/key.pem" -outform DER -out "$tmp/priv.der"
openssl pkey -in "$tmp/key.pem" -pubout -outform DER -out "$tmp/pub.der"

tail -c 32 "$tmp/priv.der" > "$tmp/mesh-key"
tail -c 32 "$tmp/pub.der" | od -An -v -tx1 | tr -d ' \n' > "$script_dir/mesh-key.$host.public"

sops --config "$repo_root/.sops.yaml" \
  encrypt --input-type binary --output-type json \
  --filename-override "secrets/ncro/mesh-key.$host.secret" \
  --output "$script_dir/mesh-key.$host.secret" "$tmp/mesh-key"
