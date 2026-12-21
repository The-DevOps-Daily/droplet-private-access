#!/usr/bin/env bash
# Latency from the client to the private service, RUNS rounds, methods interleaved.
# Metrics (ms): icmp (ping RTT, not possible through the Cloudflare tunnel),
# warm (HTTP GET /ping on a reused connection), cold (new connection per request).
# Output: results/raw/latency.csv  method,run,metric,ms
. "$(dirname "$0")/lib.sh"
RUNS="${RUNS:-5}"; out="$ROOT/results/raw/latency.csv"
echo "method,run,metric,ms" > "$out"
declare -A HOST=( [direct]=$SERVER_IP [wg]=$WG_SERVER [ts]=$TS_SERVER_IP )
declare -A URL=( [direct]=http://$SERVER_IP:8080 [wg]=http://$WG_SERVER:8080 [ts]=http://$TS_SERVER_IP:8080 [cf]=$CF_URL )
for run in $(seq 1 "$RUNS"); do
  for m in direct wg ts cf; do
    if [ -n "${HOST[$m]:-}" ]; then
      cli "ping -n -q -c 1 ${HOST[$m]} >/dev/null; ping -n -c 20 -i 0.2 ${HOST[$m]} | grep -oE 'time=[0-9.]+' | cut -d= -f2" \
        | sed "s/^/$m,$run,icmp,/" >> "$out"
    fi
    # warm: 51 requests on one connection, drop the first (it pays for the connect)
    # one -o per URL, otherwise curl prints the later bodies into this stream
    cli "curl -s $(printf -- "-o /dev/null ${URL[$m]}/ping %.0s" $(seq 51)) -w '%{http_code} %{time_total}\n' | tail -n +2" \
      | awk -v p="$m,$run,warm," '$1 == 200 {printf "%s%.3f\n", p, $2*1000}' >> "$out"
    cli "for i in \$(seq 20); do curl -s -o /dev/null -w '%{http_code} %{time_total}\n' ${URL[$m]}/ping; done" \
      | awk -v p="$m,$run,cold," '$1 == 200 {printf "%s%.3f\n", p, $2*1000}' >> "$out"
  done
  log "latency run $run done"
done
cli "tailscale status | grep -E 'dpa-server' | sed -E 's/$SERVER_IP/<server-public-ip>/g; s/[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/<other-ip>/g'" > "$ROOT/results/raw/tailscale-path.txt" || true
