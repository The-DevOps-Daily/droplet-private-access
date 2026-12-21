#!/usr/bin/env bash
# Delete everything the lab created: droplets, firewalls, Tailscale devices,
# the Tailscale auth keys (TS_API: a script that calls the Tailscale API). Safe to run more than once.
. "$(dirname "$0")/lib.sh"
for id in ${SERVER_ID:-} ${CLIENT_ID:-}; do doctl compute droplet delete -f "$id" 2>/dev/null && log "deleted droplet" || true; done
for id in ${FW_SERVER_ID:-} ${FW_CLIENT_ID:-}; do doctl compute firewall delete -f "$id" 2>/dev/null && log "deleted firewall" || true; done
if [ -n "${TS_API:-}" ]; then
  for d in ${TS_DEVICE_IDS:-}; do "$TS_API" DELETE "/device/$d" >/dev/null && log "deleted tailscale device" || true; done
  for k in ${TS_KEY_IDS:-}; do "$TS_API" DELETE "/tailnet/-/keys/$k" >/dev/null && log "deleted tailscale key" || true; done
fi
doctl compute droplet list --tag-name "$TAG" --format ID,Name --no-header
