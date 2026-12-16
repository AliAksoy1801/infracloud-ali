#!/bin/bash
# =====================================================================
# deploy_docker.sh - Automatische deployment met Docker (namiddag)
# Wat:   1) prep_docker.sh uitvoeren op de server (Docker installeren/controleren)
#        2) laatste versie ophalen uit GitHub (clone of pull)
#        3) images bouwen: flask-app-image en flask-app-login-image
#        4) venv-apps stoppen (ze gebruiken dezelfde poorten)
#        5) backup van users.db + oude containers verwijderen (alleen als ze bestaan)
#        6) nieuwe containers starten (login-app met named volume voor de database)
#        7) docker ps, docker port, curl-test en commit-vergelijking
# Waar:  op de LABVM. Alle server-commando's gaan via SSH.
# Start: bash labvm/deploy_docker.sh      (vanuit de map devnet)
# Mag twee keer na elkaar draaien zonder fouten.
# =====================================================================
set -e   # stop bij de eerste fout

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/config.sh"

remote 'sudo -n true' 2>/dev/null || { echo "FOUT: geen SSH-verbinding of sudo vraagt een wachtwoord op $SERVER"; exit 1; }

# ---------------------------------------------------------------------
stap "1/7 prep_docker.sh op de server"
# De repo staat er misschien nog niet: we sturen het lokale script via SSH (bash -s = lees script van stdin)
remote 'bash -s' < "$SCRIPT_DIR/../server/prep_docker.sh"

# ---------------------------------------------------------------------
stap "2/7 Code ophalen uit GitHub"
remote "REPO_URL=$REPO_URL BRANCH=$BRANCH bash -s" <<'EOF'
set -e
REPO_DIR="$HOME/infracloud-ali"
if [ -d "$REPO_DIR/.git" ]; then
    echo "Repo bestaat al -> git pull"
    git -C "$REPO_DIR" pull --ff-only origin "$BRANCH"
else
    echo "Eerste keer -> git clone"
    git clone --branch "$BRANCH" "$REPO_URL" "$REPO_DIR"
fi
git -C "$REPO_DIR" log --oneline -1
EOF

# ---------------------------------------------------------------------
stap "3/7 Images bouwen"
remote "sudo docker build -t $IMAGE_APP $REMOTE_APPS/flask_app"
remote "sudo docker build -t $IMAGE_LOGIN $REMOTE_APPS/flask_app_login"
remote "sudo docker images | grep -E 'REPOSITORY|flask-app'"

# ---------------------------------------------------------------------
stap "4/7 venv-apps stoppen (zelfde poorten $PORT_APP en $PORT_LOGIN)"
remote "bash $REMOTE_APPS/server/stop_venv.sh flask_app"
remote "bash $REMOTE_APPS/server/stop_venv.sh flask_app_login"

# ---------------------------------------------------------------------
stap "5/7 Backup database + oude containers verwijderen (alleen als ze bestaan)"
remote "CONTAINER_APP=$CONTAINER_APP CONTAINER_LOGIN=$CONTAINER_LOGIN bash -s" <<'EOF'
set -e
mkdir -p "$HOME/flask_backups"
# Backup van de database uit de draaiende login-container (docker cp = kopiëren container -> host)
if [ -n "$(sudo docker ps -q --filter "name=^${CONTAINER_LOGIN}$")" ]; then
    BACKUP="$HOME/flask_backups/users_docker_$(date +%Y%m%d_%H%M%S).db"
    sudo docker cp "$CONTAINER_LOGIN:/app/data/users.db" "$BACKUP" && sudo chown "$(id -u):$(id -g)" "$BACKUP"
    echo "Backup: $BACKUP"
fi
for C in "$CONTAINER_APP" "$CONTAINER_LOGIN"; do
    # docker ps -a = ook gestopte containers; -q = alleen het ID
    if [ -n "$(sudo docker ps -aq --filter "name=^${C}$")" ]; then
        echo "Container $C bestaat -> stoppen en verwijderen"
        sudo docker stop "$C" >/dev/null
        sudo docker rm "$C" >/dev/null
    else
        echo "Container $C bestaat nog niet"
    fi
done
EOF

# ---------------------------------------------------------------------
stap "6/7 Nieuwe containers starten"
# -d                        : op de achtergrond (detached)
# --restart unless-stopped  : opnieuw starten na crash of reboot, behalve als jij hem stopte
# -p HOST:CONTAINER         : poort op de server koppelen aan poort in de container
# -v volume:/app/data       : named volume, de database overleeft docker rm
# -e                        : omgevingsvariabele meegeven
# Het volume kan nog bestanden van root bevatten (oudere versie die als root draaide).
# De container draait nu als appuser (UID 10001): maak die eigenaar van het volume.
# Dit gebruikt het net gebouwde image, dus er is geen download nodig. Mag elke keer draaien.
remote "sudo docker run --rm --user root -v $VOLUME_LOGIN:/app/data $IMAGE_LOGIN chown -R 10001:10001 /app/data"
remote "sudo docker run -d --restart unless-stopped --name $CONTAINER_APP -p $PORT_APP:5050 $IMAGE_APP"
remote "sudo docker run -d --restart unless-stopped --name $CONTAINER_LOGIN -p $PORT_LOGIN:5051 \
    -v $VOLUME_LOGIN:/app/data -e DATABASE_PATH=/app/data/users.db \
    -e SECRET_KEY=\"\$(cat \$HOME/flask_data/secret_key)\" $IMAGE_LOGIN"

# ---------------------------------------------------------------------
stap "7/7 Controle"
sleep 3
remote "sudo docker ps --filter name=flask-app"
echo "--- gebruiker in de container (mag NIET root zijn)"
remote "sudo docker exec $CONTAINER_LOGIN id"
echo "--- docker port"
remote "sudo docker port $CONTAINER_APP; sudo docker port $CONTAINER_LOGIN"
echo "--- curl"
remote "curl -s -o /dev/null -w 'flask_app       http://localhost:$PORT_APP   -> HTTP %{http_code}\n' http://localhost:$PORT_APP/"
remote "curl -s -o /dev/null -w 'flask_app_login http://localhost:$PORT_LOGIN   -> HTTP %{http_code}\n' http://localhost:$PORT_LOGIN/"
remote "curl -s http://localhost:$PORT_APP/ | grep -o 'Versie [0-9]*' | head -1"

SERVER_COMMIT=$(remote "git -C $REMOTE_REPO rev-parse HEAD")
GITHUB_COMMIT=$(git ls-remote "$REPO_URL" "refs/heads/$BRANCH" | cut -f1)
echo "Commit op de server : $SERVER_COMMIT"
echo "Commit op GitHub    : $GITHUB_COMMIT"
if [ "$SERVER_COMMIT" = "$GITHUB_COMMIT" ]; then
    echo "OK: de containers zijn gebouwd uit de laatste versie op GitHub"
else
    echo "LET OP: de server staat NIET op de laatste commit"
fi
echo
echo "Deployment (Docker) klaar. Intern: http://$SERVER_IP:$PORT_APP en http://$SERVER_IP:$PORT_LOGIN"
