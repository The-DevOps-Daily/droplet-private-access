# droplet-private-access

Three ways to reach a private service on a DigitalOcean droplet, measured on
two of the smallest droplets ($4/month, 1 vCPU, 512 MB):

- **WireGuard**: kernel WireGuard, keys exchanged by hand, one UDP port open.
- **Tailscale**: the Tailscale client with a tagged pre-auth key, no inbound port.
- **Cloudflare Tunnel**: `cloudflared` quick tunnel, outbound only, no account.

The baseline is the same service reached directly on the server's public IP,
allowlisted to the client in the DigitalOcean Cloud Firewall.

Companion post: [Tailscale vs Cloudflare Tunnel vs WireGuard on a Droplet](https://devops-daily.com/posts/tailscale-cloudflare-tunnel-wireguard-droplet).

Measured on 21 December 2026 in DigitalOcean ams3 with Ubuntu 24.04, kernel
WireGuard (wireguard-tools 1.0.20210914), Tailscale 1.106.6, cloudflared
2026.12.2 and nginx-light.

## Layout

```text
dpa-client (ams3)                         dpa-server (ams3)
  curl / ping  --- public internet --->    nginx :8080 on 127.0.0.1, wg0, tailscale0,
                                           and the public IP (client only)
               --- WireGuard udp/51820 --> wg0 10.44.0.1
               --- Tailscale (outbound) -> tailscale0
               --- Cloudflare edge <------ cloudflared (outbound)
```

The client cannot reach the server's VPC address, so every path crosses the public network,
the way it would from a laptop. Both droplets have a Cloud Firewall attached by
droplet ID plus a host nftables default-drop, and `02-harden.sh` proves from
outside that a test listener is unreachable before anything else is installed.

The order matters: firewall first, then the service. `01-create.sh` attaches the
Cloud Firewalls by droplet ID and applies the host default-drop from cloud-init
`bootcmd` (inline, because `bootcmd` runs before `write_files`). `02-harden.sh`
installs the final host rules and proves from outside that a test port is
closed; it exits non-zero if not, and only then does `03-service.sh` install
nginx. If the check fails, run `99-destroy.sh` instead of continuing.

## Run it

You need `doctl` (authenticated), `nmap`, `python3`, a Tailscale tailnet where
you can create two tagged pre-auth keys (the server's tag only needs to
receive connections), and about an hour. Cost: two $4/month droplets for about
three hours is a few cents.

```bash
ADMIN_IP=$(curl -s -4 ifconfig.me) SSH_KEY_ID=<doctl compute ssh-key list> ./scripts/01-create.sh
./scripts/02-harden.sh          # host firewalls, then prove they are closed from outside
./scripts/03-service.sh         # nginx + a 100 MB random file
./scripts/04-no-vpc.sh         # no VPC shortcut between the droplets
TS_AUTHKEY_SERVER=... TS_AUTHKEY_CLIENT=... N=5 ./scripts/10-setup-runs.sh   # timed setups
./scripts/20-latency.sh         # ping, warm and cold HTTP, 5 rounds
./scripts/21-throughput.sh      # 100 MB download, 5 rounds
./scripts/30-reboot.sh          # reboot the server 3 times while probing
./scripts/31-netchange.sh       # 10 s client outage + new UDP source port, 4 rounds
./scripts/40-scan.sh            # what the internet can see
./scripts/50-lockdown.sh        # drop all inbound rules except SSH, retry every path
python3 scripts/summarize.py    # results/summary.md + summary.json
./scripts/99-destroy.sh         # droplets, firewalls, Tailscale devices and key
```

`lab.env` (gitignored) holds the IPs and IDs; nothing in `results/` contains an
IP address or a tunnel hostname.

## What the scripts found on the way

- Two droplets in one region share a VPC, and Tailscale picks the VPC path.
  `04-no-vpc.sh` blocks it, because a laptop has no such path.
- Tailscale also finds the server's WireGuard address and will run inside the
  WireGuard tunnel if it can. The same script drops Tailscale's UDP port on `wg0`.
- `tailscale logout` leaves the device in the tailnet; `99-destroy.sh` deletes
  them through the API.
- A quick tunnel's hostname can take from a few seconds to over a minute to
  resolve, and once it never did. Its hostname changes on every restart.

## Results

See [results/summary.md](results/summary.md). Raw samples are in `results/raw/`.
