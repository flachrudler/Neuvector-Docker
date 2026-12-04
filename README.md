# NeuVector Docker – PoC

Zentrales NeuVector-Management auf Ubuntu 24.04 LTS (amd64). Native Docker-Unterstützung ist abgekündigt; kein Produktionsstandard.

## Installation

Vorab `REPO_URL` lokal auf die autorisierte Clone-URL setzen. Privates Repository mit eingerichtetem SSH-Zugang klonen:

```bash
sudo apt-get update
sudo apt-get install -y git openssh-client
git clone "$REPO_URL" neuvector-docker
cd neuvector-docker
sudo bash install-neuvector.sh
```

Das Skript installiert Docker Engine und Compose aus dem offiziellen Docker-APT-Repository, Controller, Manager und Scanner. Konfiguration: `/opt/neuvector`, persistenter Zustand: `/var/neuvector`. Bestehende Compose-Datei und .env werden nicht überschrieben. Standardversion 5.6.4; Scanner verwendet latest mit täglichem Update.

## Voraussetzungen

Eigenständiger Ubuntu-Host oder VM mit systemd als PID 1. Ubuntu innerhalb eines Docker-Containers (Docker-in-Docker) wird nicht unterstützt. WSL2 ist für dieses Deployment nicht validiert.

## Datenschutz

Keine personenbezogenen Daten, internen Adressen, Kundeninformationen, Original-Logs oder Secrets versionieren. Beispiele verwenden ausschließlich Platzhalter. Private Sichtbarkeit und Commit-Metadaten separat prüfen.

## Zugriff

```bash
ssh -N -L 8443:127.0.0.1:8443 USER@HOST
```

Browser: https://localhost:8443 (initial selbstsigniertes Zertifikat). Initial admin/admin, Passwort sofort ändern. GUI und Federation sind zunächst an Loopback gebunden.

## Betrieb

```bash
cd /opt/neuvector # als root oder nach sudo -i
 docker compose ps
 docker compose logs --tail=100
 systemctl list-timers neuvector*
```

Den Schlüssel `/opt/neuvector/secrets/store_passphrase` separat und geschützt sichern. Keine Secrets ins Repository übernehmen. Der Controller ist privilegiert; Docker-Socket-Zugriff ist sicherheitskritisch.

## Kubernetes

Separates NeuVector-Helm-Deployment erforderlich. Federation über privates Netzwerk/VPN vorbereiten, FED_BIND_IP in /opt/neuvector/.env anpassen. Konkrete Docker-zu-Kubernetes-Federation, Firewall-Regeln und Kompatibilität im PoC validieren. Keine öffentliche Freigabe.

## Validierungsstatus

Kein Live-Deployment durchgeführt. Image-Verfügbarkeit, Controller- und Scanner-Funktion, Verschlüsselung, Federation und Kubernetes-Kompatibilität vor Einsatz prüfen. HTTPS-Erreichbarkeit allein ist kein vollständiger Healthcheck. Langfristig Kubernetes/K3s bevorzugen.

## Referenzen

- https://docs.docker.com/engine/install/ubuntu/
- https://open-docs.neuvector.com/deploying/docker/
- https://open-docs.neuvector.com/navigation/multicluster/
