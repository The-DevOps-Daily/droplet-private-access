#!/usr/bin/env bash
# Create a server and a client droplet (smallest size), then attach one DO Cloud
# Firewall to each BY DROPLET ID. Usage: ADMIN_IP=<your public IP> SSH_KEY_ID=<id> ./01-create.sh
. "$(dirname "$0")/lib.sh"
: "${ADMIN_IP:?set ADMIN_IP to the public IP you run these scripts from}"
: "${SSH_KEY_ID:?set SSH_KEY_ID (doctl compute ssh-key list)}"
setenv ADMIN_IP "$ADMIN_IP"

# Host firewall from first boot: drop everything except SSH from ADMIN_IP.
userdata=$(mktemp)
cat > "$userdata" <<UD
#cloud-config
write_files:
  - path: /etc/nftables.conf
    content: |
      #!/usr/sbin/nft -f
      table inet lab
      delete table inet lab
      table inet lab {
        chain input {
          type filter hook input priority -10; policy drop;
          iif lo accept
          ct state established,related accept
          ip saddr $ADMIN_IP tcp dport 22 accept
        }
      }
# bootcmd runs BEFORE write_files, so the early rules are inline here, not
# read from /etc/nftables.conf (which does not exist yet at that point).
bootcmd:
  - [ sh, -c, "nft add table inet lab && nft add chain inet lab input '{ type filter hook input priority -10; policy drop; }' && nft add rule inet lab input iif lo accept && nft add rule inet lab input ct state established,related accept && nft add rule inet lab input ip saddr $ADMIN_IP tcp dport 22 accept" ]
# runcmd: load the same rules from the file (fails loudly) and keep them across reboots
runcmd:
  - [ nft, -f, /etc/nftables.conf ]
  - [ systemctl, enable, --now, nftables ]
UD

for role in server client; do
  id=$(doctl compute droplet create "dpa-$role" --region "$REGION" --size "$SIZE" --image "$IMAGE" \
        --ssh-keys "$SSH_KEY_ID" --tag-name "$TAG" --user-data-file "$userdata" --wait \
        --format ID --no-header)
  ip=$(doctl compute droplet get "$id" --format PublicIPv4 --no-header)
  up=$(echo "$role" | tr a-z A-Z)
  setenv "${up}_ID" "$id"; setenv "${up}_IP" "$ip"
  log "created dpa-$role"
done
rm -f "$userdata"

# Cloud firewalls, attached by droplet ID (a tag-only attachment did not filter
# freshly created droplets in an earlier lab of ours).
out='protocol:tcp,ports:all,address:0.0.0.0/0 protocol:udp,ports:all,address:0.0.0.0/0 protocol:icmp,address:0.0.0.0/0'
fw_srv=$(doctl compute firewall create --name dpa-server-fw --droplet-ids "$SERVER_ID" \
  --inbound-rules "protocol:tcp,ports:22,address:$ADMIN_IP/32 protocol:tcp,ports:8080,address:$CLIENT_IP/32 protocol:icmp,address:$CLIENT_IP/32 protocol:udp,ports:51820,address:0.0.0.0/0" \
  --outbound-rules "$out" --format ID --no-header)
fw_cli=$(doctl compute firewall create --name dpa-client-fw --droplet-ids "$CLIENT_ID" \
  --inbound-rules "protocol:tcp,ports:22,address:$ADMIN_IP/32" \
  --outbound-rules "$out" --format ID --no-header)
setenv FW_SERVER_ID "$fw_srv"; setenv FW_CLIENT_ID "$fw_cli"
log "firewalls attached by droplet ID"
