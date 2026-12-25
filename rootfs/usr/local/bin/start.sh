#!/bin/sh
# Starts the three neutral-named components:
#   core    = Mihomo (userspace OpenVPN outbound, VLESS+WS listeners)
#   edge    = Caddy (path router + subscription feed + cover page)
#   refresh = periodic dual-source pool refresher with hot-reload
# Secrets come from environment variables, never baked into the image:
#   APP_UUID, APP_FEED_TOKEN, APP_DOMAIN (public hostname, for the feed)
set -e
mkdir -p /tmp/lists /etc/app/feed /tmp/app
for f in /etc/app/seeds/*.yaml; do
  b=$(basename "$f")
  [ -f "/tmp/lists/$b" ] || cp "$f" "/tmp/lists/$b"
done
sed "s/__APP_UUID__/${APP_UUID}/g" /etc/app/core.yaml.tmpl > /tmp/app/core.yaml
sed "s/__APP_FEED_TOKEN__/${APP_FEED_TOKEN}/g" /etc/app/edge.conf.tmpl > /tmp/app/edge.conf
# Generate the combined subscription feed at runtime.
if [ -n "$APP_DOMAIN" ] && [ -n "$APP_UUID" ]; then
  : > /tmp/app/links.txt
  while IFS= read -r cc; do
    [ -n "$cc" ] || continue
    lower=$(printf '%s' "$cc" | tr 'A-Z' 'a-z')
    printf 'vless://%s@%s:443?encryption=none&security=tls&sni=%s&fp=chrome&type=ws&host=%s&path=%%2Fch%%2F%s#%s-Home\n' \
      "$APP_UUID" "$APP_DOMAIN" "$APP_DOMAIN" "$APP_DOMAIN" "$lower" "$cc" >> /tmp/app/links.txt
  done < /etc/app/seeds/countries.txt
  base64 /tmp/app/links.txt | tr -d '\n' > /etc/app/feed/list.txt
fi
GOMEMLIMIT=280MiB /usr/local/bin/core -d /tmp -f /tmp/app/core.yaml &
GOMEMLIMIT=48MiB /usr/local/bin/refresh &
exec env GOMEMLIMIT=64MiB /usr/local/bin/edge run --config /tmp/app/edge.conf --adapter caddyfile
