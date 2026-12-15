#!/bin/bash
# =====================================================================
# start_venv.sh - Start ÉÉN app op de achtergrond met de Python van zijn venv
# Wat:   nohup python -u <app>.py > <app>.log 2>&1 &   en de PID bewaren met $!
# Waar:  op de CML Linux-server
# Start: bash ~/infracloud-ali/devnet/server/start_venv.sh flask_app
#        bash ~/infracloud-ali/devnet/server/start_venv.sh flask_app_login
# Voorwaarde: prep_venv.sh is al uitgevoerd.
# =====================================================================
set -e   # stop bij de eerste fout

APP="$1"
APPS_DIR="$HOME/infracloud-ali/devnet"
VENV_DIR="$HOME/venvs"
DATA_DIR="$HOME/flask_data/login"
RUN_DIR="$HOME/flask_run"
SECRET_FILE="$HOME/flask_data/secret_key"

# Welke poort hoort bij welke app?
case "$APP" in
    flask_app)       PORT=5050 ;;
    flask_app_login) PORT=5051 ;;
    *) echo "Gebruik: $0 flask_app|flask_app_login"; exit 1 ;;
esac

PID_FILE="$RUN_DIR/$APP.pid"
LOG_FILE="$RUN_DIR/$APP.log"
mkdir -p "$RUN_DIR"

# Draait de app al? (kill -0 = "bestaat dit proces?", stuurt geen echt signaal)
if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
    echo "[start_venv] $APP draait al met PID $(cat "$PID_FILE")"
    exit 0
fi

# Omgevingsvariabelen voor de app
export PORT
if [ "$APP" = "flask_app_login" ]; then
    export DATABASE_PATH="$DATA_DIR/users.db"     # database BUITEN de repo-map
    export SECRET_KEY="$(cat "$SECRET_FILE")"     # geheim, niet uit git
fi

cd "$APPS_DIR/$APP"
# nohup     : proces blijft leven als de SSH-sessie sluit (negeert het "hangup"-signaal)
# python -u : unbuffered, logregels komen meteen in het logbestand
# > log 2>&1: normale output (1) én foutmeldingen (2) in hetzelfde logbestand
# < /dev/null: geen invoer nodig, zodat SSH niet blijft wachten
# &         : op de achtergrond starten
nohup "$VENV_DIR/$APP/bin/python" -u "$APP.py" > "$LOG_FILE" 2>&1 < /dev/null &
echo $! > "$PID_FILE"   # $! = PID van het laatst gestarte achtergrondproces

sleep 2
if kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
    echo "[start_venv] $APP gestart: PID $(cat "$PID_FILE"), poort $PORT, log $LOG_FILE"
else
    echo "[start_venv] FOUT: $APP is meteen gestopt. Laatste logregels:"
    tail -n 20 "$LOG_FILE"
    rm -f "$PID_FILE"
    exit 1
fi
