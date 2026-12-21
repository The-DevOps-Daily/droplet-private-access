#!/usr/bin/env bash
# The "private service": nginx serving a tiny /ping and a 100 MiB random file.
# It listens only on loopback (for cloudflared), the WireGuard and Tailscale
# addresses, and the public IP for the direct baseline (allowlisted to the client).
. "$(dirname "$0")/lib.sh"
srv "export DEBIAN_FRONTEND=noninteractive; apt-get -qq update && apt-get -qq install -y nginx-light >/dev/null
mkdir -p /srv/private && echo pong > /srv/private/ping
[ -f /srv/private/blob100m ] || head -c 100M /dev/urandom > /srv/private/blob100m
echo 'net.ipv4.ip_nonlocal_bind=1' > /etc/sysctl.d/90-nonlocal.conf && sysctl -q -p /etc/sysctl.d/90-nonlocal.conf
rm -f /etc/nginx/sites-enabled/default"
"$(dirname "$0")/render-nginx.sh"
