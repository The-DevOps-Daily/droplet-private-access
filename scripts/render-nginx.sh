#!/usr/bin/env bash
# (Re)write the nginx site with one listen line per access path.
. "$(dirname "$0")/lib.sh"
listens="    listen 127.0.0.1:8080;\n    listen $WG_SERVER:8080;\n    listen $SERVER_IP:8080;"
[ -n "${TS_SERVER_IP:-}" ] && listens="$listens\n    listen $TS_SERVER_IP:8080;"
srv "cat > /etc/nginx/sites-enabled/private.conf" <<EOF2
server {
$(printf "$listens")
    root /srv/private;
    default_type application/octet-stream;
    add_header Cache-Control "no-store" always;
    access_log off;
    sendfile on;
}
EOF2
srv "nginx -t -q && systemctl reload-or-restart nginx && systemctl enable -q nginx && ss -tlnH 'sport = :8080' | awk '{print \$4}' | sed -E 's/^[0-9.]+:/<addr>:/' | sort | uniq -c"
