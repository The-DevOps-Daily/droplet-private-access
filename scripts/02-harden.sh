#!/usr/bin/env bash
# Install the final host firewalls and PROVE from outside that nothing else is
# reachable, before any service is installed.
. "$(dirname "$0")/lib.sh"
for h in "$SERVER_IP" "$CLIENT_IP"; do
  for i in $(seq 1 60); do ssh "${SSHO[@]}" "root@$h" true 2>/dev/null && break; sleep 5; done
done
srv "cloud-init status --wait >/dev/null; true"; cli "cloud-init status --wait >/dev/null; true"

# Server: SSH from the admin IP, the two tunnel interfaces, the direct baseline
# (tcp/8080 and ping from the client only) and the WireGuard port.
srv "cat > /etc/nftables.conf" <<EOF2
#!/usr/sbin/nft -f
table inet lab
delete table inet lab
table inet lab {
  chain input {
    type filter hook input priority -10; policy drop;
    iif lo accept
    ct state established,related accept
    ip saddr $ADMIN_IP tcp dport 22 accept
    iifname { "wg0", "tailscale0" } accept
    ip saddr $CLIENT_IP tcp dport 8080 accept
    ip saddr $CLIENT_IP icmp type echo-request accept
    udp dport 51820 accept
  }
}
EOF2
srv "nft -f /etc/nftables.conf && systemctl enable --now nftables >/dev/null 2>&1; nft list table inet lab | grep -c accept"
cli "nft list table inet lab | grep -c accept"

# Both cloud firewalls must list the droplet ID they protect.
doctl compute firewall get "$FW_SERVER_ID" --format DropletIDs --no-header | grep -q "$SERVER_ID"
doctl compute firewall get "$FW_CLIENT_ID" --format DropletIDs --no-header | grep -q "$CLIENT_ID"

# Prove it: open a throwaway listener on 0.0.0.0:9999 (server also 8080) and
# check that it times out from this machine (outside) on both droplets.
srv "nohup python3 -m http.server 9999 >/dev/null 2>&1 & nohup python3 -m http.server 8080 >/dev/null 2>&1 & sleep 1"
cli "nohup python3 -m http.server 9999 >/dev/null 2>&1 & sleep 1"
fail=0
for t in "$SERVER_IP:9999" "$SERVER_IP:8080" "$CLIENT_IP:9999"; do
  if curl -s -m 5 -o /dev/null "http://$t/"; then echo "OPEN from outside: ${t%%:*}=<ip> port ${t##*:}"; fail=1
  else echo "closed from outside: port ${t##*:} on $([ "${t%%:*}" = "$SERVER_IP" ] && echo server || echo client)"; fi
done
# From the client: 8080 must answer (baseline allowlist), 9999 must not.
cli "curl -s -m 5 -o /dev/null -w 'client->server:8080 %{http_code}\n' http://$SERVER_IP:8080/ ; curl -s -m 5 -o /dev/null http://$SERVER_IP:9999/ && echo 'client->server:9999 OPEN' || echo 'client->server:9999 closed'"
srv "pkill -f 'http.server' || true"; cli "pkill -f 'http.server' || true"
[ "$fail" = 0 ] || { echo "FIREWALL CHECK FAILED: destroy the lab (99-destroy.sh)"; exit 1; }
echo "firewall proven closed from outside"
