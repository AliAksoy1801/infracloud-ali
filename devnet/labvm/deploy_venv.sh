#!/bin/bash
# =====================================================================
# deploy_venv.sh - Automatische deployment met Python venv (voormiddag)
# Wat:   1) SSH-verbinding met de CML-server testen
#        2) code ophalen uit GitHub (1ste keer git clone, daarna git pull)
#        3) prep_venv.sh uitvoeren op de server (software, mappen, venvs)
#        4) backup van users.db, draaiende apps/containers op dezelfde poort stoppen
#        5) beide apps starten met nohup (PID bewaard met $!)
#        6) testen met curl + commit op de server vergelijken met GitHub
# Waar:  op de LABVM. Alle server-commando's gaan via SSH.
# Start: bash labvm/deploy_venv.sh      (vanuit de map devnet)
# Instellingen (IP, poorten, repo): labvm/config.sh
# =====================================================================
set -e   # stop bij de eerste fout: een halve deployment is erger dan geen

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/config.sh"

# ---------------------------------------------------------------------
stap "1/6 SSH-verbinding met $SERVER"
remote 'echo "Verbonden met $(hostname) als $(whoami)"'
# sudo -n = niet om een wachtwoord vragen; faalt als sudo een wachtwoord wil
if ! remote 'sudo -n true' 2>/dev/null; then
    echo "FOUT: sudo vraagt een wachtwoord op de server. Zie docs/UITLEG.md (sudo zonder wachtwoord)."
    exit 1
fi

# ---------------------------------------------------------------------
stap "2/6 Code ophalen uit GitHub ($REPO_URL, branch $BRANCH)"
# Heredoc met 'EOF': de tekst wordt NIET lokaal ingevuld, alles draait op de server
remote "REPO_URL=$REPO_URL BRANCH=$BRANCH bash -s" <<'EOF'
set -e
REPO_DIR="$HOME/infracloud-ali"
# git nodig om te kunnen clonen (prep_venv.sh installeert de rest)
if ! command -v git >/dev/null 2>&1; then
    sudo apt-get update && sudo apt-get install -y git
fi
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
stap "3/6 prep_venv.sh op de server"
remote "bash $REMOTE_APPS/server/prep_venv.sh"

# ---------------------------------------------------------------------
stap "4/6 Backup database + oude processen/containers stoppen"
remote 'bash -s' <<'EOF'
set -e
DB="$HOME/flask_data/login/users.db"
if [ -f "$DB" ]; then
    mkdir -p "$HOME/flask_backups"
    cp "$DB" "$HOME/flask_backups/users_venv_$(date +%Y%m%d_%H%M%S).db"
    echo "Backup gemaakt van $DB in ~/flask_backups/"
fi
# Containers die dezelfde poort gebruiken stoppen (alleen als Docker er is en ze draaien)
if command -v docker >/dev/null 2>&1; then
    for C in flask-app flask-app-login; do
        if [ -n "$(sudo docker ps -q --filter "name=^${C}$")" ]; then
            echo "Container $C draait op dezelfde poort -> docker stop $C"
            sudo docker stop "$C"
        fi
    done
fi
EOF
remote "bash $REMOTE_APPS/server/stop_venv.sh flask_app"
remote "bash $REMOTE_APPS/server/stop_venv.sh flask_app_login"

# ---------------------------------------------------------------------
stap "5/6 Apps starten met nohup"
remote "bash $REMOTE_APPS/server/start_venv.sh flask_app"
remote "bash $REMOTE_APPS/server/start_venv.sh flask_app_login"

# ---------------------------------------------------------------------
stap "6/6 Testen"
sleep 2
remote "curl -s -o /dev/null -w 'flask_app       http://localhost:$PORT_APP   -> HTTP %{http_code}\n' http://localhost:$PORT_APP/"
remote "curl -s -o /dev/null -w 'flask_app_login http://localhost:$PORT_LOGIN   -> HTTP %{http_code}\n' http://localhost:$PORT_LOGIN/"
remote "curl -s http://localhost:$PORT_APP/ | grep -o 'Versie [0-9]*' | head -1"
remote "ss -lntp | grep -E ':($PORT_APP|$PORT_LOGIN) '" || echo "LET OP: geen proces gevonden op poort $PORT_APP of $PORT_LOGIN"

SERVER_COMMIT=$(remote "git -C $REMOTE_REPO rev-parse HEAD")
GITHUB_COMMIT=$(git ls-remote "$REPO_URL" "refs/heads/$BRANCH" | cut -f1)
echo "Commit op de server : $SERVER_COMMIT"
echo "Commit op GitHub    : $GITHUB_COMMIT"
if [ "$SERVER_COMMIT" = "$GITHUB_COMMIT" ]; then
    echo "OK: de server draait de laatste versie uit GitHub"
else
    echo "LET OP: de server staat NIET op de laatste commit"
fi
echo
echo "Deployment (venv) klaar. Intern: http://$SERVER_IP:$PORT_APP en http://$SERVER_IP:$PORT_LOGIN"
