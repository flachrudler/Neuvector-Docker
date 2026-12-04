#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
trap 'echo "ERROR: Zeile $LINENO fehlgeschlagen" >&2' ERR
[[ $EUID -eq 0 ]] || { echo 'Bitte mit sudo starten.'; exit 1; }
. /etc/os-release
[[ $ID == ubuntu && $VERSION_ID == 24.04 ]] || { echo 'Ubuntu 24.04 LTS erforderlich.'; exit 1; }
[[ $(dpkg --print-architecture) == amd64 ]] || { echo 'amd64 erforderlich.'; exit 1; }
if [[ $(cat /proc/1/comm) != systemd || ! -d /run/systemd/system ]]; then
  echo 'ERROR: Eigenständiger Ubuntu-Host oder VM mit systemd als PID 1 erforderlich.' >&2
  echo 'Docker-in-Docker wird nicht unterstützt. Keine Pakete installiert.' >&2
  exit 1
fi
if [[ -e /.dockerenv || -e /run/.containerenv ]]; then
  echo 'ERROR: Installation innerhalb eines Containers wird nicht unterstützt.' >&2
  exit 1
fi
NV_VERSION=${NV_VERSION:-5.6.4}
[[ $NV_VERSION =~ ^5\.[0-9]+\.[0-9]+$ ]] || exit 1
SOURCE_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
DIR=/opt/neuvector
STATE=/var/neuvector
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl openssl
install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
cat > /etc/apt/sources.list.d/docker.sources <<APT
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: ${UBUNTU_CODENAME:-$VERSION_CODENAME}
Components: stable
Architectures: amd64
Signed-By: /etc/apt/keyrings/docker.asc
APT
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker
install -d -m 0700 "$DIR" "$DIR/secrets" "$STATE"
cd "$DIR"
sh "$SOURCE_DIR/scripts/init-certs.sh" "$DIR/secrets"
if [[ ! -s secrets/store_passphrase ]]; then
  if [[ -n $(find "$STATE" -mindepth 1 -print -quit) ]]; then
    echo 'Persistenter Zustand vorhanden, aber Schlüssel fehlt.' >&2; exit 1
  fi
  openssl rand -base64 48 > secrets/store_passphrase
fi
chmod 0600 secrets/store_passphrase
if [[ ! -e .env ]]; then
  printf 'NV_VERSION=%s\nFED_BIND_IP=127.0.0.1\n' "$NV_VERSION" > .env
fi
if [[ ! -e compose.yaml ]]; then
cat > compose.yaml <<'YAML'
name: neuvector
services:
  controller:
    image: neuvector/controller:${NV_VERSION}
    container_name: neuvector.controller
    pid: host
    privileged: true
    restart: unless-stopped
    environment:
      CLUSTER_JOIN_ADDR: controller
      NV_PLATFORM_INFO: platform=Docker
      STORE_PASSPHRASE_FILE: /run/secrets/store_passphrase
    ports:
      - "${FED_BIND_IP}:11443:11443"
    volumes:
      - /var/neuvector:/var/neuvector
      - /var/run/docker.sock:/var/run/docker.sock:ro
      - ./secrets/internal/ca.cert:/etc/neuvector/certs/internal/ca.cert:ro
      - ./secrets/internal/cert.pem:/etc/neuvector/certs/internal/cert.pem:ro
      - ./secrets/internal/cert.key:/etc/neuvector/certs/internal/cert.key:ro
      - /proc:/host/proc:ro
      - /sys/fs/cgroup:/host/cgroup:ro
      - ./secrets/store_passphrase:/run/secrets/store_passphrase:ro
  manager:
    image: neuvector/manager:${NV_VERSION}
    container_name: neuvector.manager
    restart: unless-stopped
    depends_on:
      - controller
    environment:
      CTRL_SERVER_IP: controller
    ports:
      - "127.0.0.1:8443:8443"
  scanner:
    image: neuvector/scanner:latest
    container_name: neuvector.scanner
    restart: unless-stopped
    depends_on:
      - controller
    environment:
      CLUSTER_JOIN_ADDR: controller
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock:ro
      - ./secrets/internal/ca.cert:/etc/neuvector/certs/internal/ca.cert:ro
      - ./secrets/internal/cert.pem:/etc/neuvector/certs/internal/cert.pem:ro
      - ./secrets/internal/cert.key:/etc/neuvector/certs/internal/cert.key:ro
YAML
fi
# Migrate existing generated Compose files without replacing custom settings.
if ! grep -q '/etc/neuvector/certs/internal/ca.cert' compose.yaml; then
  cp -p compose.yaml compose.yaml.pre-tls
  sed -i '/^      - \/var\/run\/docker.sock:\/var\/run\/docker.sock:ro$/a\
      - ./secrets/internal/ca.cert:/etc/neuvector/certs/internal/ca.cert:ro\n      - ./secrets/internal/cert.pem:/etc/neuvector/certs/internal/cert.pem:ro\n      - ./secrets/internal/cert.key:/etc/neuvector/certs/internal/cert.key:ro' compose.yaml
fi
chmod 0600 .env compose.yaml
docker compose config -q
docker compose pull
docker compose up -d
cat > /etc/systemd/system/neuvector-scanner-update.service <<'UNIT'
[Unit]
Description=NeuVector scanner image update
After=docker.service
Requires=docker.service
[Service]
Type=oneshot
WorkingDirectory=/opt/neuvector
ExecStart=/usr/bin/docker compose pull scanner
ExecStart=/usr/bin/docker compose up -d --no-deps scanner
UNIT
cat > /etc/systemd/system/neuvector-scanner-update.timer <<'UNIT'
[Unit]
Description=Daily NeuVector scanner image update
[Timer]
OnCalendar=daily
RandomizedDelaySec=30min
Persistent=true
[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now neuvector-scanner-update.timer
ready=0
for ((i=0;i<60;i++)); do
  if curl -kfsS --max-time 3 https://127.0.0.1:8443/ -o /dev/null; then ready=1; break; fi
  sleep 3
done
docker compose ps
if docker compose logs --since 30s controller 2>&1 | grep -E 'failed to reload internal certificate|Process ctrl exit status|FATA\|CTL' >/dev/null; then
  echo 'Controller startup failure detected.' >&2; exit 1
fi
if [[ $ready != 1 ]]; then
  echo 'Web-GUI nicht erreichbar; docker compose logs --tail=100 prüfen.' >&2; exit 1
fi
echo 'Web-GUI erreichbar. Controller und Scanner zusätzlich in GUI prüfen.'
echo 'SSH-Tunnel: ssh -N -L 8443:127.0.0.1:8443 USER@HOST'
echo 'Browser: https://localhost:8443 — initial admin/admin; sofort ändern.'
echo 'Federation zunächst nur auf Loopback. Schlüssel separat sichern.'
