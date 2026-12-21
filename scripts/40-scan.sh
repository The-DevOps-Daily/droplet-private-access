#!/usr/bin/env bash
# What can the internet see? Scan the server from this admin machine (allowed
# SSH only) and from the client (allowlisted for the direct baseline), list
# what listens on the server, and fetch the quick-tunnel URL from outside.
# IPs are replaced with labels before anything is written.
. "$(dirname "$0")/lib.sh"
o="$ROOT/results/raw/scan-${LABEL:-all-rules}.txt"
mask() { sed -E "s/$SERVER_IP/<server>/g; s/$CLIENT_IP/<client>/g; s/$ADMIN_IP/<admin>/g; s/https:\/\/[a-z0-9-]+\.trycloudflare\.com/<quick-tunnel-url>/g; s/100\.[0-9]+\.[0-9]+\.[0-9]+/<tailscale-ip>/g; s/fd7a:115c:a1e0:[0-9a-f:]+/<tailscale-ip6>/g; /^(Starting|Nmap done|Host is up|Service detection)/d"; }
{
echo "## from the admin machine: TCP top 1000 + UDP 51820,41641"
sudo nmap -Pn -sS -T4 --top-ports 1000 "$SERVER_IP" | mask
sudo nmap -Pn -sU -p 51820,41641 "$SERVER_IP" | mask
echo; echo "## from the client: TCP top 1000 + UDP 51820,41641"
cli "command -v nmap >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get -qq install -y nmap >/dev/null 2>&1; nmap -Pn -sS -T4 --top-ports 1000 $SERVER_IP; nmap -Pn -sU -p 51820,41641 $SERVER_IP" | mask
echo; echo "## listening sockets on the server"
srv "ss -tulnH | awk '{print \$1, \$5}' | sort -u" | mask
echo; echo "## the quick-tunnel URL fetched from the admin machine (not allowlisted anywhere)"
curl -s -m 10 -o /dev/null -w "GET <quick-tunnel-url>/ping -> HTTP %{http_code}\n" "$CF_URL/ping"
echo "## direct :8080 from the admin machine"
curl -s -m 5 -o /dev/null -w "HTTP %{http_code}\n" "http://$SERVER_IP:8080/ping" || echo "timed out"
} > "$o" 2>&1
cat "$o"
