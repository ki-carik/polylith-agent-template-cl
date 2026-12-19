#!/bin/bash
# EC2 user data for the {{PROJECT_NAME}} server (Amazon Linux 2023, x86_64).
# Runs once at first boot: a pinned and checksum-verified Caddy, 1 GiB swap,
# service users and folders. `extras/deploy-ec2/deploy.sh` installs the binary,
# Caddy config, systemd units and settings afterwards. The app is one SBCL
# binary: nothing else to install.
set -euo pipefail

APP="{{PROJECT_NAME}}"

CADDY_VERSION=2.11.9
# sha512 of caddy_<version>_linux_amd64.tar.gz, from the release's _checksums.txt
CADDY_SHA512=0e85544340290a16ce4bfb76fe7d65e9de1bf3a6e67f5ccfff30b30d27ea4c73e078077b7bf3e58ae60b6b12e44327705287059c775bca5782e8ee85ea7edd75

# The binary is built for x86_64 (SBCL publishes no arm64 Linux binary to build with).
[ "$(uname -m)" = x86_64 ] || { echo "bootstrap.sh: needs an x86_64 instance" >&2; exit 1; }

if [ ! -f /swapfile ]; then
  dd if=/dev/zero of=/swapfile bs=1M count=1024
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap defaults 0 0' >> /etc/fstab
fi

id "$APP" >/dev/null 2>&1 ||
  useradd --system --home-dir "/var/lib/$APP" --shell /sbin/nologin "$APP"
id caddy >/dev/null 2>&1 ||
  useradd --system --home-dir /var/lib/caddy --create-home --shell /sbin/nologin caddy

install -d -o "$APP" -g "$APP" -m 700 "/var/lib/$APP"
install -d -o root -g root -m 755 "/opt/$APP" /etc/caddy
install -d -o root -g "$APP" -m 750 "/etc/$APP"

work="$(mktemp -d)"
curl -fsSL -o "$work/caddy.tgz" \
  "https://github.com/caddyserver/caddy/releases/download/v${CADDY_VERSION}/caddy_${CADDY_VERSION}_linux_amd64.tar.gz"
echo "${CADDY_SHA512}  $work/caddy.tgz" | sha512sum -c -
tar -xzf "$work/caddy.tgz" -C "$work" caddy
install -o root -g root -m 755 "$work/caddy" /usr/bin/caddy
rm -rf "$work"
