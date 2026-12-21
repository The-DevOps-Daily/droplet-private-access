# Results summary

Medians; spread in brackets. Raw data in `raw/`.

## Latency (ms)

| Path | metric | median | per-run medians | p90 | samples |
|---|---|---|---|---|---|
| Direct (IP allowlist) | icmp | 0.8 | 0.68-0.91 | 1.58 | 100 |
| Direct (IP allowlist) | warm | 0.66 | 0.56-1.20 | 1.30 | 250 |
| Direct (IP allowlist) | cold | 2.42 | 1.93-2.95 | 3.91 | 100 |
| WireGuard | icmp | 1.07 | 0.99-1.10 | 1.29 | 100 |
| WireGuard | warm | 0.73 | 0.70-0.81 | 1.01 | 250 |
| WireGuard | cold | 2.11 | 1.91-2.38 | 2.56 | 100 |
| Tailscale | icmp | 1.58 | 1.34-1.82 | 2.09 | 100 |
| Tailscale | warm | 1.47 | 1.08-1.95 | 3.23 | 250 |
| Tailscale | cold | 3.42 | 2.90-7.48 | 8.24 | 100 |
| Cloudflare quick tunnel | warm | 22.19 | 20.26-23.26 | 38.12 | 250 |
| Cloudflare quick tunnel | cold | 105.29 | 97.64-109.49 | 138.13 | 100 |

## Throughput, 100 MiB download (Mbit/s)

| Path | median | min-max | runs |
|---|---|---|---|
| Direct (IP allowlist) | 2373.8 | 2272.3-2576.9 | 5 |
| WireGuard | 504.3 | 488.5-509.5 | 5 |
| Tailscale | 838.7 | 590.7-886.5 | 5 |
| Cloudflare quick tunnel | 462.7 | 399.3-528.2 | 5 |

## Setup time from a clean droplet pair (s)

| Method | total median | min-max | packages installed at | configured at | runs |
|---|---|---|---|---|---|
| WireGuard | 24.3 | 23.6-33.6 | 17.3 | 23.2 | 5 |
| Tailscale | 31.9 | 27.9-37.6 | 21.3 | 24.9 | 5 |
| Cloudflare quick tunnel | 17.8 | 16.3-36.4 | 4.2 | 11.9 | 4 |

Quick tunnel: hostname resolvable at 1.1.1.1 after a median 16.7 s.

## Server reboot: seconds after `reboot` until the path answers again

| Path | median | min-max | runs answered again | runs where the first probe already answered |
|---|---|---|---|---|
| Direct (IP allowlist) | 21.2 | 21.1-24.1 | 3/3 | 0 |
| WireGuard | 23.8 | 23.3-29.8 | 3/3 | 0 |
| Tailscale | 28.3 | 28.0-30.1 | 3/3 | 0 |
| Cloudflare quick tunnel | 47.8 | 30.3-91.6 | 3/3 | 0 |

SSH answered again after a median 28.0 s; cloudflared logged its first registered tunnel connection after 28.8 s.

## Client network change: seconds after the network comes back until the path answers

| Path | median | min-max | runs answered again | runs where the first probe already answered |
|---|---|---|---|---|
| Direct (IP allowlist) | 0.0 | 0.0-0.0 | 6/6 | 6 |
| WireGuard | 0.0 | 0.0-0.0 | 6/6 | 6 |
| Tailscale | 1.45 | 0.0-2.7 | 6/6 | 2 |
| Cloudflare quick tunnel | 0.0 | 0.0-0.0 | 6/6 | 6 |

## CPU busy during 5 x 100 MiB downloads (%, one sample each)

| Path | server | client | Mbit/s |
|---|---|---|---|
| Direct (IP allowlist) | 8 | 31 | 2051 |
| WireGuard | 46 | 89 | 476 |
| Tailscale | 43 | 76 | 840 |
| Cloudflare quick tunnel | 62 | 19 | 500 |

## Setup failures

```text
cf run 5 (2026-12-21 17:11 UTC): cloudflared logged a new quick-tunnel hostname and a registered connection after 5 s, but the hostname was still NXDOMAIN at 1.1.1.1 and at the droplet resolver 5 minutes later. Setup counted as failed; the service was restarted to get a new hostname.
After that restart, the next hostname resolved after 94 s. New hostnames after the three reboots answered 1.5 to 62 s after cloudflared registered (see reboot.csv).
```

## Lockdown: only SSH inbound, new sessions

```text
server cloud firewall inbound rules now: 1 (SSH from the admin IP only)
direct: 0/20 requests answered
wg: 0/20 requests answered
ts: 20/20 requests answered
cf: 20/20 requests answered
tailscale path: pong from dpa-server-7 (<tailscale-ip>) via <public ip:port> in 1ms
```

