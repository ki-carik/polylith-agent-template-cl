#!/bin/bash
# Runs ON the instance (as root, via SSM) for every deploy: installs the jar,
# Caddy config and systemd units uploaded by deploy.sh, renders
# /etc/<app>/env from SSM Parameter Store, restarts, and health-checks.
# Never prints setting values (secrets live there).
#
# Settings: every parameter under /<app>/ becomes one env line named after the
# parameter, e.g. /<app>/APP_ADMIN_TOKEN (SecureString) -> APP_ADMIN_TOKEN=...
# The fixed lines below come first; a parameter with the same name overrides
# them (later lines win in a systemd EnvironmentFile).
# Usage: install-release.sh <region> <domain>
set -euo pipefail
REGION="$1"
DOMAIN="$2"
APP="{{PROJECT_NAME}}"
HEALTH_URL="http://127.0.0.1:8080/" # point at a cheap health endpoint if you have one
SRC="$(cd "$(dirname "$0")" && pwd)"

cloud-init status --wait >/dev/null || true # first deploy: wait for bootstrap.sh

install -o root -g root -m 644 "$SRC/$APP.jar" "/opt/$APP/$APP.jar"
install -o root -g root -m 644 "$SRC/Caddyfile" /etc/caddy/Caddyfile
install -o root -g root -m 644 "$SRC/caddy.service" /etc/systemd/system/caddy.service
install -o root -g root -m 644 "$SRC/app.service" "/etc/systemd/system/$APP.service"
printf 'APP_DOMAIN=%s\n' "$DOMAIN" > /etc/caddy/env

umask 077
env_tmp="$(mktemp)"
{
  echo "PORT=8080"
  echo "DATA_DIR=/var/lib/$APP" # rename to the env var your app reads, or drop
  aws ssm get-parameters-by-path --region "$REGION" --path "/$APP/" \
      --with-decryption --query 'Parameters[].[Name,Value]' --output text |
    while IFS=$'\t' read -r name value; do
      key="${name##*/}"
      [[ "$key" =~ ^[A-Z_][A-Z0-9_]*$ ]] || continue # only env-var-shaped names
      printf '%s=%s\n' "$key" "$value"
    done
} > "$env_tmp"
install -o root -g "$APP" -m 640 "$env_tmp" "/etc/$APP/env"
rm -f "$env_tmp"
echo "settings: $(cut -d= -f1 "/etc/$APP/env" | tr '\n' ' ')"

systemctl daemon-reload
systemctl enable caddy "$APP"
systemctl restart "$APP"
systemctl reload-or-restart caddy

for _ in $(seq 90); do
  if curl -fs -o /dev/null "$HEALTH_URL"; then
    echo "$APP healthy"
    exit 0
  fi
  sleep 1
done
journalctl -u "$APP" -n 40 --no-pager
exit 1
