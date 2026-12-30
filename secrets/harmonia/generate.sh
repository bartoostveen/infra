#!/usr/bin/env nix
#!nix shell --inputs-from . nixpkgs#nix nixpkgs#sops --command bash
# shellcheck shell=bash

set -euo pipefail
umask 077

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"
key_name="${1:-cache.bartoostveen.nl-1}"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

nix key generate-secret --key-name "$key_name" > "$tmp/secret"
tr -d '\n' < "$tmp/secret" > "$tmp/secret-plain"
nix key convert-secret-to-public < "$tmp/secret-plain" > "$script_dir/signing-key.pub"

sops --config "$repo_root/.sops.yaml" \
  encrypt --input-type binary --output-type json \
  --filename-override secrets/harmonia/signing-key.secret \
  --output "$script_dir/signing-key.secret" "$tmp/secret-plain"
