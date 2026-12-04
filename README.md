# NeuVector Docker – PoC

Zentrales NeuVector-Management auf Ubuntu 24.04 LTS (amd64). Native Docker-Unterstützung ist abgekündigt; kein Produktionsstandard.

## Installation

Privates Repository mit eingerichtetem GitHub-SSH-Zugang klonen:

```bash
sudo apt-get update
sudo apt-get install -y git openssh-client
git clone git@github.com:flachrudler/Neuvector-Docker.git
cd Neuvector-Docker
sudo bash install-neuvector.sh
```

Das Skript installiert Docker Engine und Compose aus dem offiziellen Docker-APT-Repository, Controller, Manager und Scanner. Konfiguration: `/opt/neuvector`, persistenter Zustand: `/var/neuvector`. Bestehende Compose-Datei und .env werden nicht überschrieben. Standardversion 5.6.4; Scanner verwendet latest mit täglichem Update.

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

## PSKE

Separates NeuVector-Helm-Deployment erforderlich. Federation über privates Netzwerk/VPN vorbereiten, FED_BIND_IP in /opt/neuvector/.env anpassen. Konkrete Docker-zu-PSKE-Federation, Firewall-Regeln und Kompatibilität im PoC validieren. Keine öffentliche Freigabe.

## Validierungsstatus

Kein Live-Deployment durchgeführt. Image-Verfügbarkeit, Controller- und Scanner-Funktion, Verschlüsselung, Federation und PSKE-Kompatibilität vor Einsatz prüfen. HTTPS-Erreichbarkeit allein ist kein vollständiger Healthcheck. Langfristig Kubernetes/K3s bevorzugen.

## Referenzen

- https://docs.docker.com/engine/install/ubuntu/
- https://open-docs.neuvector.com/deploying/docker/
- https://open-docs.neuvector.com/navigation/multicluster/
