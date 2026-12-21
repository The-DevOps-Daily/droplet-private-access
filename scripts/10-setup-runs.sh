#!/usr/bin/env bash
# Time each method's setup N times from a clean state (teardown first).
# Output: results/raw/setup.csv  method,run,seconds
. "$(dirname "$0")/methods.sh"
N="${N:-3}"; out="$ROOT/results/raw/setup.csv"
[ -f "$out" ] || echo "method,run,seconds,installed_s,configured_s,dns_s" > "$out"
S="${START:-1}"; for run in $(seq "$S" $((S + N - 1))); do
  for m in ${METHODS:-wg ts cf}; do
    teardown_$m
    export PHASES=$(mktemp)
    t0=$(now); setup_$m; t1=$(now)
    row=$(python3 -c "
p=dict(l.strip().split(',') for l in open('$PHASES'))
print(','.join(f'{float(v)-$t0:.1f}' if v else '' for v in ($t1, p['installed'], p['configured'], p.get('dns'))))")
    rm -f "$PHASES"; echo "$m,$run,$row" >> "$out"; log "$m run $run: $row"
  done
done
