#!/usr/bin/env bash
# Add or remove a Tineo-Office (RADIUS) device, then apply.
# Usage: ./radius-user.sh add|rm NAME
set -euo pipefail
cd "$(dirname "$0")"

action=${1:-}
name=${2:-}
key='["TF_VAR_radius_passwords"]'
[[ $action =~ ^(add|rm)$ && -n $name ]] || { echo "usage: $0 add|rm NAME" >&2; exit 1; }

map=$(sops -d --extract "$key" secrets.sops.yaml)
if [[ $action == add ]]; then
  jq -e --arg n "$name" 'has($n)' <<<"$map" >/dev/null && { echo "$name already exists" >&2; exit 1; }
  pw=$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | head -c 24)
  map=$(jq -c --arg n "$name" --arg p "$pw" '.[$n] = $p' <<<"$map")
else
  jq -e --arg n "$name" 'has($n)' <<<"$map" >/dev/null || { echo "$name not found" >&2; exit 1; }
  map=$(jq -c --arg n "$name" 'del(.[$n])' <<<"$map")
fi

printf '%s' "$map" | jq -Rs . | sops set --value-stdin secrets.sops.yaml "$key"
sops exec-env secrets.sops.yaml 'tofu apply'

if [[ $action == add ]]; then
  printf '\nTineo-Office  PEAP / MSCHAPv2  CA: do not validate\nuser:     %s\npassword: %s\n' "$name" "$pw"
fi
