#!/usr/bin/env bash
# Five back-to-back 100 MiB downloads per path (one connection), sampling the server's and client's CPU
# (from /proc/stat) over the transfer. Whole-machine CPU, sampled
# over SSH, so the window is a little longer than the transfer: a rough signal. Output: results/raw/cpu.csv
. "$(dirname "$0")/lib.sh"
out="$ROOT/results/raw/cpu.csv"; echo "method,server_busy_pct,client_busy_pct,mbit_s" > "$out"
declare -A URL=( [direct]=http://$SERVER_IP:8080 [wg]=http://$WG_SERVER:8080 [ts]=http://$TS_SERVER_IP:8080 [cf]=$CF_URL )
stat() { $1 "head -1 /proc/stat"; }
busy() { python3 -c "
a=list(map(int,'$1'.split()[1:])); b=list(map(int,'$2'.split()[1:]))
d=[y-x for x,y in zip(a,b)]; idle=d[3]+d[4]; print(round(100*(sum(d)-idle)/sum(d)))"; }
for m in direct wg ts cf; do
  s0=$(stat srv); c0=$(stat cli)
  # prints: total_bytes seconds, then the client's /proc/stat line
  r=$(cli "t0=\$(date +%s.%N); b=\$(curl -s $(printf -- "-o /dev/null ${URL[$m]}/blob100m %.0s" 1 2 3 4 5) -w '%{size_download}\n' | paste -sd+ | bc); echo \$b \$(echo \"\$(date +%s.%N) - \$t0\" | bc); head -1 /proc/stat")
  s1=$(stat srv)
  set -- $r
  [ "$1" = 524288000 ] || { log "$m: incomplete download ($1 bytes), skipped"; continue; }
  mb=$(python3 -c "print(round($1*8/$2/1e6))"); shift 2; c1="$*"
  echo "$m,$(busy "$s0" "$s1"),$(busy "$c0" "$c1"),$mb" >> "$out"
done
cat "$out"
