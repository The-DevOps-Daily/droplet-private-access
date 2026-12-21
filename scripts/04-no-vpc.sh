#!/usr/bin/env bash
# Both droplets share a VPC, and Tailscale will happily use it. A laptop has no
# such shortcut, so drop client traffic to the server's VPC address. (Taking
# eth1 down is not an option: the droplet's DNS resolver lives in the VPC.)
. "$(dirname "$0")/lib.sh"
sv=$(srv "ip -4 -o addr show eth1 | awk '{print \$4}' | cut -d/ -f1")
cli "nft list table inet novpc >/dev/null 2>&1 || { nft add table inet novpc; nft add chain inet novpc out '{ type filter hook output priority 0; }'; nft add rule inet novpc out ip daddr $sv drop; }"
cli "ping -c1 -W1 $sv >/dev/null && echo 'VPC path still open' || echo 'VPC path blocked'"
# Tailscale also discovers the WireGuard addresses (10.44.0.x) as endpoints and
# will tunnel inside WireGuard if allowed. Keep it on the public path.
for h in srv cli; do
  $h "nft list table inet notsoverwg >/dev/null 2>&1 || { nft add table inet notsoverwg; nft add chain inet notsoverwg out '{ type filter hook output priority 0; }'; nft add rule inet notsoverwg out oifname wg0 udp dport 41641 drop; }"
done
