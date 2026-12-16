#!/bin/bash
# =====================================================================
# config.sh - ALLE instellingen van mijn omgeving op één plaats
# Waar:  LABVM. Dit script start je niet zelf: de andere labvm-scripts
#        lezen het in met "source config.sh".
# Pas hier de waarden aan als je IP-adressen of poorten anders zijn.
# Je kan een waarde ook eenmalig overschrijven, bv.:
#        SERVER_IP=10.10.20.50 bash labvm/deploy_docker.sh
# Geen "set -e" hier: dit bestand bevat alleen instellingen en wordt ingelezen
# door scripts die zelf al "set -e" gebruiken.
# =====================================================================

# --- CML Linux-server ---
SERVER_USER="${SERVER_USER:-cisco}"
SERVER_IP="${SERVER_IP:-10.123.0.254}"
SERVER="$SERVER_USER@$SERVER_IP"
# SSH-poort: 22 als je rechtstreeks op de server kan (LABVM in het interne netwerk).
# Via de router (DevNet-sandbox): extern IP van router-1 + poort 2222 (Static PAT 2222 -> 10.123.0.254:22), bv.:
#   SERVER_IP=10.10.20.xxx SSH_PORT=2222 bash labvm/deploy_docker.sh
SSH_PORT="${SSH_PORT:-22}"

# SSH-opties: BatchMode=yes = nooit om een wachtwoord vragen (we gebruiken een SSH-sleutel),
# ConnectTimeout = niet eindeloos wachten als de server niet bereikbaar is
SSH_OPTS="-p $SSH_PORT -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new"

# --- GitHub ---
REPO_URL="${REPO_URL:-https://github.com/AliAksoy1801/infracloud-ali.git}"
BRANCH="${BRANCH:-main}"

# --- Mappen op de SERVER (enkele aanhalingstekens: $HOME wordt pas op de server ingevuld) ---
REMOTE_REPO='$HOME/infracloud-ali'          # git clone komt hier
REMOTE_APPS='$HOME/infracloud-ali/devnet'   # hierin staan flask_app/ en flask_app_login/

# --- Poorten ---
PORT_APP=5050           # flask_app op de server en in de container
PORT_LOGIN=5051         # flask_app_login op de server en in de container
EXT_PORT_APP=50505      # extern op de router (Static PAT)
EXT_PORT_LOGIN=50506    # extern op de router (Static PAT)

# --- Docker-namen ---
IMAGE_APP="flask-app-image"
IMAGE_LOGIN="flask-app-login-image"
CONTAINER_APP="flask-app"
CONTAINER_LOGIN="flask-app-login"
VOLUME_LOGIN="flask_login_data"

# --- Hulpfuncties voor alle labvm-scripts ---
# remote "commando": voert een commando uit op de server via SSH
remote() {
    ssh $SSH_OPTS "$SERVER" "$@"
}
# stap "titel": duidelijke titel met tijd in de output
stap() {
    echo
    echo "=================================================================="
    echo "[$(date '+%H:%M:%S')] $1"
    echo "=================================================================="
}
