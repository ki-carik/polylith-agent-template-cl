#!/bin/bash
# EC2 user data for the {{PROJECT_NAME}} server (Amazon Linux 2023, arm64).
# Runs once at first boot: Java 21, a pinned and checksum-verified Caddy,
# 1 GiB swap, service users and folders. `deploy/ec2/deploy.sh` installs the
# jar, Caddy config, systemd units and settings afterwards.
set -euo pipefail

APP="{{PROJECT_NAME}}"

CADDY_VERSION=2.11.9
CADDY_SHA512=9e5e76d7888542924de2c25353ae87c5f77e2a22c5b1198633cae13688922282e05383d142599205c88d8d80eee5e967d291214d7abce4835329a191b20dd6e0

dnf install -y java-21-amazon-corretto-headless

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
  "https://github.com/caddyserver/caddy/releases/download/v${CADDY_VERSION}/caddy_${CADDY_VERSION}_linux_arm64.tar.gz"
echo "${CADDY_SHA512}  $work/caddy.tgz" | sha512sum -c -
tar -xzf "$work/caddy.tgz" -C "$work" caddy
install -o root -g root -m 755 "$work/caddy" /usr/bin/caddy
rm -rf "$work"
