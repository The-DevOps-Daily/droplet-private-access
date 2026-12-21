#!/usr/bin/env bash
# Runs ON THE CLIENT. start: one probe loop per method, GET /ping every ~0.25 s
# with a 1 s timeout, URLs read from /root/url_<method> on every try (so a new
# quick-tunnel hostname can be swapped in). stop: end the loops.
case "$1" in
start)
  rm -f /root/probe.log; touch /root/probing
  exec </dev/null >/dev/null 2>&1
  for m in direct wg ts cf; do
    ( while [ -f /root/probing ]; do
        t=$(date +%s.%N); r=$(curl -s -m 1 "$(cat /root/url_$m)/ping")
        [ "$r" = pong ] && echo "$t $m 1" || echo "$t $m 0"; sleep 0.25
      done >> /root/probe.log ) </dev/null 2>/dev/null &
  done ;;
stop) rm -f /root/probing; sleep 2 ;;
esac
