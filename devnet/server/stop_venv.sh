#!/bin/bash
# =====================================================================
# stop_venv.sh - Stopt ÉÉN venv-app netjes via zijn PID-bestand.
#                De andere app blijft gewoon draaien.
# Waar:  op de CML Linux-server
# Start: bash ~/infracloud-ali/devnet/server/stop_venv.sh flask_app
#        bash ~/infracloud-ali/devnet/server/stop_venv.sh flask_app_login
# Geen fout als de app niet draait (zo kan een deployscript dit altijd aanroepen).
# =====================================================================
set -e   # stop bij de eerste fout

APP="$1"
RUN_DIR="$HOME/flask_run"
case "$APP" in
    flask_app)       PORT=5050 ;;
    flask_app_login) PORT=5051 ;;
    *) echo "Gebruik: $0 flask_app|flask_app_login"; exit 1 ;;
esac
PID_FILE="$RUN_DIR/$APP.pid"

if [ ! -f "$PID_FILE" ]; then
    echo "[stop_venv] $APP: geen PID-bestand, draait niet (via venv)"
    exit 0
fi

PID="$(cat "$PID_FILE")"
if kill -0 "$PID" 2>/dev/null; then
    echo "[stop_venv] $APP stoppen (PID $PID) met SIGTERM"
    kill "$PID"                       # vriendelijk vragen om te stoppen (SIGTERM)
    for i in 1 2 3 4 5 6 7 8 9 10; do # max. 10 seconden wachten
        kill -0 "$PID" 2>/dev/null || break
        sleep 1
    done
    if kill -0 "$PID" 2>/dev/null; then
        echo "[stop_venv] reageert niet, forceren met kill -9"
        kill -9 "$PID"
    fi
else
    echo "[stop_venv] $APP: PID $PID bestond niet meer (oud PID-bestand)"
fi
rm -f "$PID_FILE"

# Controle: luistert er nog iets op de poort? (ss -lnt = luisterende TCP-poorten)
if ss -lnt | grep -q ":$PORT "; then
    echo "[stop_venv] LET OP: poort $PORT is nog bezet:"
    ss -lntp | grep ":$PORT " || true
else
    echo "[stop_venv] $APP gestopt, poort $PORT is vrij"
fi
