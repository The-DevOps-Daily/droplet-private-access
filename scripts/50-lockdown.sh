#!/usr/bin/env bash
# Remove every inbound rule from the server's cloud firewall except SSH from the
# admin IP, then force NEW sessions for each method and see which still work.
. "$(dirname "$0")/lib.sh"
o="$ROOT/results/raw/lockdown.txt"
doctl compute firewall remove-rules "$FW_SERVER_ID" --inbound-rules \
  "protocol:tcp,ports:8080,address:$CLIENT_IP/32 protocol:icmp,address:$CLIENT_IP/32 protocol:udp,ports:51820,address:0.0.0.0/0"
sleep 30
{
echo "server cloud firewall inbound rules now: $(doctl compute firewall get "$FW_SERVER_ID" -o json | python3 -c 'import json,sys; print(len(json.load(sys.stdin)[0]["inbound_rules"]))') (SSH from the admin IP only)"
# new WireGuard flow: change the client source port so no old firewall state applies
cli "wg set wg0 listen-port 51901; sleep 1; wg set wg0 peer \$(wg show wg0 peers) endpoint $SERVER_IP:51820"
# new Tailscale sessions on both ends
srv "systemctl restart tailscaled"; cli "systemctl restart tailscaled"
# new cloudflared connections (a quick tunnel gets a new hostname on restart)
since=$(srv date +%s); srv "systemctl restart cf-quick"
. "$(dirname "$0")/methods.sh"; CF_URL=$(cf_url "$since"); setenv CF_URL "$CF_URL"
wait_ok "$CF_URL/ping" || echo "quick tunnel hostname did not answer within 120 s"
sleep 20
for p in "direct http://$SERVER_IP:8080" "wg http://$WG_SERVER:8080" "ts http://$TS_SERVER_IP:8080" "cf $CF_URL"; do
  set -- $p
  ok=$(cli "n=0; for i in \$(seq 1 20); do [ \"\$(curl -s -m 2 $2/ping)\" = pong ] && n=\$((n+1)); sleep 0.5; done; echo \$n")
  echo "$1: $ok/20 requests answered"
done
echo "tailscale path: $(cli "tailscale ping -c 3 $TS_SERVER_IP 2>&1 | tail -1" | sed -E 's/via $SERVER_IP:[0-9]+/via <server-public-ip:port>/; s/via [0-9.]+:[0-9]+/via <other-ip:port>/; s/100\.[0-9.]+/<tailscale-ip>/; s/DERP\(([a-z]+)\)/DERP(<region>)/')"
} | tee "$o"
