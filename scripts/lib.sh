#!/usr/bin/env bash
# Shared helpers. Every script sources lab.env (written by 01-create.sh, gitignored).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENVF="$ROOT/lab.env"
[ -f "$ENVF" ] && . "$ENVF"
REGION="${REGION:-ams3}"
SIZE="${SIZE:-s-1vcpu-512mb-10gb}"
IMAGE="${IMAGE:-ubuntu-24-04-x64}"
TAG="${TAG:-dpa-lab}"
WG_SERVER=10.44.0.1
WG_CLIENT=10.44.0.2
SSHO=(-o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$ROOT/.known_hosts" -o ConnectTimeout=5 -o BatchMode=yes -o LogLevel=ERROR)
srv() { ssh "${SSHO[@]}" "root@$SERVER_IP" "$@"; }
cli() { ssh "${SSHO[@]}" "root@$CLIENT_IP" "$@"; }
setenv() { # setenv KEY VALUE: add or replace a line in lab.env
  umask 077; touch "$ENVF"; chmod 600 "$ENVF"
  grep -v "^$1=" "$ENVF" > "$ENVF.tmp" || true; echo "$1=$2" >> "$ENVF.tmp"; mv "$ENVF.tmp" "$ENVF"; export "$1=$2"
}
now() { date +%s.%N; }
log() { echo "[$(date -u +%H:%M:%S)] $*" >&2; }
