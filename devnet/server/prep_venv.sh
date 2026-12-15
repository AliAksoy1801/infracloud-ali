#!/bin/bash
# =====================================================================
# prep_venv.sh - Preparation script voor de venv-deployment (voormiddag)
# Wat:   1) installeert git, python3, pip en venv (alleen als ze ontbreken)
#        2) maakt de nodige mappen aan
#        3) maakt eenmalig een geheime SECRET_KEY aan (buiten git)
#        4) maakt per app een venv BUITEN de repo-map en installeert de dependencies
# Waar:  op de CML Linux-server
# Start: bash ~/infracloud-ali/devnet/server/prep_venv.sh
#        (labvm/deploy_venv.sh doet dit automatisch via SSH)
# Mag meerdere keren draaien: bestaande mappen/venvs blijven, pip slaat
# pakketten over die al geïnstalleerd zijn ("Requirement already satisfied").
# =====================================================================

# set -e: stop het script METEEN als een commando faalt (exitcode niet 0).
# Zo start de app nooit met een half geïnstalleerde omgeving.
set -e

# --- Variabelen ---
APPS_DIR="$HOME/infracloud-ali/devnet"     # code (uit GitHub)
VENV_DIR="$HOME/venvs"                     # venvs, buiten de repo-map
DATA_DIR="$HOME/flask_data/login"          # login-database, buiten de repo-map
RUN_DIR="$HOME/flask_run"                  # logbestanden en PID-bestanden
BACKUP_DIR="$HOME/flask_backups"           # backups van users.db
SECRET_FILE="$HOME/flask_data/secret_key"  # SECRET_KEY, nooit in git
PACKAGES="git python3 python3-pip python3-venv"
APPS="flask_app flask_app_login"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') [prep_venv] $1"
}

# --- 1. Software: alleen installeren wat ontbreekt ---
MISSING=""
for PKG in $PACKAGES; do
    # dpkg -s geeft exitcode 0 als het pakket geïnstalleerd is
    if ! dpkg -s "$PKG" >/dev/null 2>&1; then
        MISSING="$MISSING $PKG"
    fi
done
if [ -n "$MISSING" ]; then
    log "Installeren:$MISSING"
    sudo apt-get update
    sudo apt-get install -y $MISSING
else
    log "Alle pakketten zijn al aanwezig ($PACKAGES)"
fi

# --- 2. Mappen (mkdir -p: geen fout als de map al bestaat) ---
mkdir -p "$VENV_DIR" "$DATA_DIR" "$RUN_DIR" "$BACKUP_DIR"
log "Mappen klaar: $VENV_DIR $DATA_DIR $RUN_DIR $BACKUP_DIR"

# --- 3. SECRET_KEY eenmalig aanmaken (alleen de eigenaar mag lezen: chmod 600) ---
if [ ! -f "$SECRET_FILE" ]; then
    python3 -c 'import secrets; print(secrets.token_hex(32))' > "$SECRET_FILE"
    chmod 600 "$SECRET_FILE"
    log "Nieuwe SECRET_KEY aangemaakt in $SECRET_FILE"
else
    log "SECRET_KEY bestaat al, blijft ongewijzigd"
fi

# --- 4. Per app een venv + dependencies ---
for APP in $APPS; do
    if [ ! -x "$VENV_DIR/$APP/bin/python" ]; then
        log "venv aanmaken: $VENV_DIR/$APP"
        python3 -m venv "$VENV_DIR/$APP"
    else
        log "venv bestaat al: $VENV_DIR/$APP"
    fi
    log "Dependencies installeren voor $APP"
    # "python -m pip" = de pip van DEZE venv gebruiken (niet de systeem-pip)
    "$VENV_DIR/$APP/bin/python" -m pip install -r "$APPS_DIR/$APP/requirements.txt"
done

log "Klaar. Python in de venvs:"
for APP in $APPS; do
    "$VENV_DIR/$APP/bin/python" -c 'import sys, importlib.metadata as m; print("  ", sys.executable, "Flask", m.version("flask"))'
done
