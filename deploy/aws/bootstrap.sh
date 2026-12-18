#!/bin/bash
# Preparation unique de l'instance EC2 (lancee par le UserData de
# cloudformation.yaml, en root, au premier demarrage).
#
# - Docker + plugin Compose (version figee, empreinte SHA-256 verifiee) ;
# - mises a jour de securite automatiques du systeme ;
# - 1 Go de swap (t3.micro : 1 Go de RAM pour 2 API + 2 PostgreSQL + Caddy) ;
# - dossiers des secrets et des sauvegardes reserves a root.
set -euo pipefail

COMPOSE_VERSION="v5.8.1"
COMPOSE_SHA256="cf2713394ca63900da5d00e0be12045634cea93a504e1ab2f2ae24eed7f2d359"

dnf install -y docker dnf-automatic
systemctl enable --now docker

plugin_dir=/usr/local/lib/docker/cli-plugins
mkdir -p "$plugin_dir"
curl -fsSL -o "$plugin_dir/docker-compose" \
  "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-linux-x86_64"
echo "${COMPOSE_SHA256}  $plugin_dir/docker-compose" | sha256sum -c -
chmod 755 "$plugin_dir/docker-compose"

# Mises a jour de securite appliquees chaque jour
sed -i 's/^upgrade_type.*/upgrade_type = security/; s/^apply_updates.*/apply_updates = yes/' \
  /etc/dnf/automatic.conf
systemctl enable --now dnf-automatic.timer

if [ ! -f /swapfile ]; then
  dd if=/dev/zero of=/swapfile bs=1M count=1024
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo "/swapfile none swap sw 0 0" >> /etc/fstab
fi

install -d -m 700 /opt/invoicepay/env /opt/invoicepay/backups
echo "Instance InvoicePay prete : en attente du premier deploiement par la CI"
