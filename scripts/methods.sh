#!/usr/bin/env bash
# setup_<method> / teardown_<method> for wg, ts and cf. Sourced by the runners.
# Each setup ends when the client gets /ping through that path.
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
APT='export DEBIAN_FRONTEND=noninteractive; apt-get -qq -o Dpkg::Use-Pty=0'

mark() { [ -n "${PHASES:-}" ] && echo "$1,$(now)" >> "$PHASES" || true; }
wait_ok() { # wait_ok URL: poll from the client until /ping answers (max 120 s)
  cli "for i in \$(seq 1 240); do [ \"\$(curl -s -m 2 $1)\" = pong ] && exit 0; sleep 0.5; done; exit 1"
}

# ---- WireGuard: kernel module, keys exchanged by us, one UDP port open ----
setup_wg() {
  for h in srv cli; do $h "$APT install -y wireguard-tools >/dev/null && umask 077 && wg genkey | tee /etc/wireguard/k | wg pubkey > /etc/wireguard/k.pub" & done; wait
  mark installed
  local spub cpub; spub=$(srv cat /etc/wireguard/k.pub); cpub=$(cli cat /etc/wireguard/k.pub)
  srv "umask 077; cat > /etc/wireguard/wg0.conf <<C
[Interface]
Address = $WG_SERVER/24
ListenPort = 51820
PrivateKey = \$(cat /etc/wireguard/k)
[Peer]
PublicKey = $cpub
AllowedIPs = $WG_CLIENT/32
C
systemctl enable -q --now wg-quick@wg0"
  cli "umask 077; cat > /etc/wireguard/wg0.conf <<C
[Interface]
Address = $WG_CLIENT/24
ListenPort = 51820
PrivateKey = \$(cat /etc/wireguard/k)
[Peer]
PublicKey = $spub
Endpoint = $SERVER_IP:51820
AllowedIPs = $WG_SERVER/32
PersistentKeepalive = 25
C
systemctl enable -q --now wg-quick@wg0"
  mark configured
  wait_ok "http://$WG_SERVER:8080/ping"
}
teardown_wg() {
  for h in srv cli; do $h "systemctl disable -q --now wg-quick@wg0 2>/dev/null; rm -rf /etc/wireguard/*; $APT purge -y wireguard-tools wireguard >/dev/null 2>&1; apt-get -qq autoremove -y >/dev/null 2>&1; apt-get clean" & done; wait
}

# ---- Tailscale: official install script, tagged pre-auth key, no inbound port ----
# TS_AUTHKEY_SERVER / TS_AUTHKEY_CLIENT: pre-auth keys from the admin console.
setup_ts() {
  srv "umask 077; cat > /root/ts.key" <<<"$TS_AUTHKEY_SERVER"
  cli "umask 077; cat > /root/ts.key" <<<"$TS_AUTHKEY_CLIENT"
  for h in srv cli; do $h "curl -fsSL https://tailscale.com/install.sh | sh >/dev/null 2>&1" & done; wait
  mark installed
  for h in srv cli; do $h "tailscale up --auth-key=file:/root/ts.key --hostname=dpa-\$(hostname | sed s/dpa-//) --accept-dns=false && rm -f /root/ts.key" & done; wait
  mark configured
  setenv TS_SERVER_IP "$(srv tailscale ip -4)"
  "$(dirname "${BASH_SOURCE[0]}")/render-nginx.sh" >/dev/null
  wait_ok "http://$TS_SERVER_IP:8080/ping"
}
teardown_ts() {
  for h in srv cli; do $h "tailscale logout >/dev/null 2>&1; $APT purge -y tailscale >/dev/null 2>&1; rm -rf /var/lib/tailscale /etc/apt/sources.list.d/tailscale.list /usr/share/keyrings/tailscale-archive-keyring.gpg; apt-get clean" & done; wait
}

# ---- Cloudflare quick tunnel: outbound only, no account, random hostname ----
setup_cf() {
  local since; since=$(srv date +%s)
  srv "curl -fsSL -o /tmp/cloudflared.deb https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64.deb && dpkg -i /tmp/cloudflared.deb >/dev/null && rm /tmp/cloudflared.deb"
  mark installed
  srv "
cat > /etc/systemd/system/cf-quick.service <<U
[Unit]
After=network-online.target
Wants=network-online.target
[Service]
ExecStart=/usr/bin/cloudflared tunnel --no-autoupdate --url http://127.0.0.1:8080
Restart=always
[Install]
WantedBy=multi-user.target
U
systemctl daemon-reload && systemctl enable -q --now cf-quick"
  setenv CF_URL "$(cf_url "$since")"
  mark configured
  # when the hostname resolves at a public resolver (bypasses the client's cache)
  cli "h=${CF_URL#https://}; for i in \$(seq 1 240); do [ -n \"\$(dig +short @1.1.1.1 \$h A)\" ] && exit 0; sleep 0.5; done; exit 1"
  mark dns
  wait_ok "$CF_URL/ping"
}
cf_url() { # cf_url SINCE_EPOCH: quick-tunnel hostname logged after SINCE (waits up to 60 s)
  srv "for i in \$(seq 1 120); do u=\$(journalctl -u cf-quick --since @$1 --no-pager -o cat | grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' | tail -1); [ -n \"\$u\" ] && echo \$u && exit 0; sleep 0.5; done; exit 1"
}
teardown_cf() {
  srv "systemctl disable -q --now cf-quick 2>/dev/null; rm -f /etc/systemd/system/cf-quick.service; systemctl daemon-reload; $APT purge -y cloudflared >/dev/null 2>&1; true"
}
