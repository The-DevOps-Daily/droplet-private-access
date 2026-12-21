#!/usr/bin/env bash
# Install the final host firewalls and PROVE from outside that nothing else is
# reachable, before any service is installed.
. "$(dirname "$0")/lib.sh"
for h in "$SERVER_IP" "$CLIENT_IP"; do
  for i in $(seq 1 60); do ssh "${SSHO[@]}" "root@$h" true 2>/dev/null && break; sleep 5; done
done
for h in srv cli; do $h "cloud-init status --wait >/dev/null" || { echo "cloud-init failed on $h"; exit 1; }; $h "nft list table inet lab >/dev/null" || { echo "host firewall missing on $h"; exit 1; }; done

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

# Prove it: serve an EMPTY directory on 0.0.0.0:9999 (server also 8080) and
# check that it times out from this machine (outside) on both droplets.
L='d=$(mktemp -d); cd $d; for p in PORTS; do nohup python3 -m http.server $p >/dev/null 2>&1 & echo $! >> /root/proof.pids; done; sleep 1'
srv "${L/PORTS/9999 8080}"; cli "${L/PORTS/9999}"
fail=0
for t in "$SERVER_IP:9999" "$SERVER_IP:8080" "$CLIENT_IP:9999"; do
  who=$([ "${t%%:*}" = "$SERVER_IP" ] && echo server || echo client)
  if curl -s -m 5 -o /dev/null "http://$t/"; then echo "OPEN from outside: port ${t##*:} on $who"; fail=1
  else echo "closed from outside: port ${t##*:} on $who"; fi
done
# The listeners must be up, or "closed" above proves nothing.
srv "curl -s -m 2 -o /dev/null http://127.0.0.1:9999/" || { echo "server listener not running"; fail=1; }
cli "curl -s -m 2 -o /dev/null http://127.0.0.1:9999/" || { echo "client listener not running"; fail=1; }
# From the client: 8080 must answer (baseline allowlist), 9999 must not.
code=$(cli "curl -s -m 5 -o /dev/null -w '%{http_code}' http://$SERVER_IP:8080/" || true)
echo "client->server:8080 $code"; [ "$code" = 200 ] || fail=1
if cli "curl -s -m 5 -o /dev/null http://$SERVER_IP:9999/"; then echo "client->server:9999 OPEN"; fail=1; else echo "client->server:9999 closed"; fi
for h in srv cli; do $h 'kill $(cat /root/proof.pids) 2>/dev/null; rm -f /root/proof.pids'; done
[ "$fail" = 0 ] || { echo "FIREWALL CHECK FAILED: destroy the lab (99-destroy.sh)"; exit 1; }
echo "firewall proven closed from outside"
