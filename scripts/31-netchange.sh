#!/usr/bin/env bash
# Simulate a client network change RUNS times: cut all client traffic for 10 s
# (SSH from the admin IP excepted), then come back with a different UDP source
# port for WireGuard and Tailscale (masquerade + conntrack flush), so the server
# sees the client at a new address:port, as after a Wi-Fi to mobile switch.
# Output: results/raw/netchange.csv  run,method,down_s,back_s (seconds after reconnect)
. "$(dirname "$0")/lib.sh"
RUNS="${RUNS:-4}"; out="$ROOT/results/raw/netchange.csv"
[ -f "$out" ] || echo "run,method,down_s,back_s" > "$out"
cli "command -v conntrack >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get -qq install -y conntrack >/dev/null"
cli "cat > /root/probe.sh" < "$ROOT/scripts/probe-client.sh"
cli "echo http://$SERVER_IP:8080 > /root/url_direct; echo http://$WG_SERVER:8080 > /root/url_wg; echo http://$TS_SERVER_IP:8080 > /root/url_ts; echo $CF_URL > /root/url_cf"
for run in $(seq "${START:-1}" $(( ${START:-1} + RUNS - 1 ))); do
  cli "bash /root/probe.sh start"; sleep 5
  # odd runs move to new source ports, even runs move back
  if [ $((run % 2)) = 1 ]; then nat="table ip netchg_nat { chain post { type nat hook postrouting priority 100; udp sport 51820 masquerade to :51900; udp sport 41641 masquerade to :41700; } }"
  else nat=""; fi
  t_up=$(cli "nft add table inet netchg; nft add chain inet netchg out '{ type filter hook output priority -5; policy drop; }'; nft add rule inet netchg out tcp sport 22 accept; \
    nft add chain inet netchg in '{ type filter hook input priority -5; policy drop; }'; nft add rule inet netchg in tcp dport 22 accept; \
    sleep 10; nft delete table ip netchg_nat 2>/dev/null; [ -n \"$nat\" ] && nft -f - <<<\"$nat\"; conntrack -F >/dev/null 2>&1; \
    t=\$(date +%s.%N); nft delete table inet netchg; echo \$t")
  sleep 60
  cli "bash /root/probe.sh stop"; cli "cat /root/probe.log" > "$ROOT/results/raw/netchange-run$run.log"
  # down is measured from the cut (t_up - 10 s), back from the reconnect
  python3 "$ROOT/scripts/events.py" "$ROOT/results/raw/netchange-run$run.log" "$t_up" | sed "s/^/$run,/" >> "$out"
  log "netchange run $run done"; tail -4 "$out" >&2
done
cli "nft delete table ip netchg_nat 2>/dev/null; true"
