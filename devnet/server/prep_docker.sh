#!/bin/bash
# =====================================================================
# prep_docker.sh - Preparation script voor de Docker-deployment (namiddag)
# Wat:   1) mappen aanmaken
#        2) git en Docker installeren als ze ontbreken (docker.io)
#        3) Docker-service aanzetten (ook na reboot) en starten
#        4) controleren of Docker werkt: docker info + hello-world
#        5) eenmalig een SECRET_KEY aanmaken (buiten git)
# Waar:  op de CML Linux-server
# Start: bash prep_docker.sh
#        (labvm/deploy_docker.sh stuurt dit script via SSH naar de server)
# Mag meerdere keren draaien zonder fouten.
# =====================================================================
set -e   # stop meteen bij een fout: geen deployment op een kapotte Docker

BACKUP_DIR="$HOME/flask_backups"
SECRET_FILE="$HOME/flask_data/secret_key"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') [prep_docker] $1"
}

# --- 1. Mappen ---
mkdir -p "$BACKUP_DIR" "$HOME/flask_data"
log "Mappen klaar: $BACKUP_DIR $HOME/flask_data"

# --- 2. Software ---
# command -v <programma> geeft exitcode 0 als het programma bestaat
if ! command -v git >/dev/null 2>&1; then
    log "git ontbreekt -> installeren"
    sudo apt-get update
    sudo apt-get install -y git
fi
if ! command -v docker >/dev/null 2>&1; then
    log "Docker ontbreekt -> docker.io installeren"
    sudo apt-get update
    sudo apt-get install -y docker.io
else
    log "Docker is al geïnstalleerd: $(docker --version)"
fi

# --- 3. Service: enable = automatisch starten na reboot, --now = nu ook starten ---
sudo systemctl enable --now docker
log "Docker-service: $(systemctl is-active docker)"

# --- 4. Werkt Docker echt? ---
sudo docker info --format 'Docker Engine {{.ServerVersion}}, {{.Containers}} container(s), {{.Images}} image(s)'
# hello-world: kleine test-container; --rm verwijdert hem meteen weer
sudo docker run --rm hello-world | grep "Hello from Docker"

# --- 5. SECRET_KEY voor de login-app ---
if [ ! -f "$SECRET_FILE" ]; then
    head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$SECRET_FILE"
    chmod 600 "$SECRET_FILE"
    log "Nieuwe SECRET_KEY aangemaakt in $SECRET_FILE"
fi
log "Klaar"
