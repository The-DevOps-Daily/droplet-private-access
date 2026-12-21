#!/usr/bin/env bash
# Reboot the server RUNS times while the client probes every path.
# Output: results/raw/reboot.csv  run,method,down_s,back_s  (seconds after `reboot`)
# For the quick tunnel, "back" is measured on the NEW hostname, which we read
# from the server journal and hand to the client (a real user would need it too).
. "$(dirname "$0")/methods.sh"
RUNS="${RUNS:-3}"; out="$ROOT/results/raw/reboot.csv"
[ -f "$out" ] || echo "run,method,down_s,back_s,ssh_back_s,tunnel_registered_s" > "$out"
cli "cat > /root/probe.sh" < "$ROOT/scripts/probe-client.sh"
for run in $(seq "${START:-1}" $(( ${START:-1} + RUNS - 1 ))); do
  cli "echo http://$SERVER_IP:8080 > /root/url_direct; echo http://$WG_SERVER:8080 > /root/url_wg; echo http://$TS_SERVER_IP:8080 > /root/url_ts; echo $CF_URL > /root/url_cf; bash /root/probe.sh start"
  sleep 5
  t0=$(cli 'date +%s.%N'); srv 'systemctl reboot' || true
  sleep 5
  for i in $(seq 1 120); do srv true 2>/dev/null && break; sleep 1; done
  ssh_back=$(python3 -c "print(round($(cli 'date +%s.%N') - $t0, 1))")
  new=$(cf_url "${t0%.*}"); setenv CF_URL "$new"; cli "echo $new > /root/url_cf"
  reg=$(srv "journalctl -u cf-quick -b -o short-unix --no-pager | grep -m1 'Registered tunnel connection' | cut -d' ' -f1")
  sleep 150
  cli "bash /root/probe.sh stop"; cli "cat /root/probe.log" > "$ROOT/results/raw/reboot-run$run.log"
  python3 "$ROOT/scripts/events.py" "$ROOT/results/raw/reboot-run$run.log" "$t0" \
    | sed "s/^/$run,/; s/\$/,$ssh_back,$(python3 -c "print(round($reg - $t0, 1))")/" >> "$out"
  log "reboot run $run done"; tail -4 "$out" >&2
  sleep 20
done
