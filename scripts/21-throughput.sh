#!/usr/bin/env bash
# Download the 100 MiB random file through each path, RUNS rounds, methods interleaved.
# Output: results/raw/throughput.csv  method,run,mbit_s,seconds
. "$(dirname "$0")/lib.sh"
RUNS="${RUNS:-5}"; out="$ROOT/results/raw/throughput.csv"
echo "method,run,mbit_s,seconds" > "$out"
declare -A URL=( [direct]=http://$SERVER_IP:8080 [wg]=http://$WG_SERVER:8080 [ts]=http://$TS_SERVER_IP:8080 [cf]=$CF_URL )
for run in $(seq 1 "$RUNS"); do
  for m in direct wg ts cf; do
    r=$(cli "curl -s -m 300 -o /dev/null -w '%{size_download} %{time_total} %{http_code}' ${URL[$m]}/blob100m")
    set -- $r
    [ "$3" = 200 ] && [ "$1" = 104857600 ] || { log "$m run $run bad download: $r"; continue; }
    echo "$m,$run,$(python3 -c "print(round($1*8/$2/1e6,1))"),$2" >> "$out"
  done
  log "throughput run $run done"
done
