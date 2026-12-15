#!/bin/bash
# =====================================================================
# show_db.sh - Toont de gebruikers in de login-database (venv én Docker)
# Waar:  op de LABVM (leest via SSH de database op de CML-server)
# Start: bash labvm/show_db.sh
# Wachtwoorden staan NIET in de database, alleen een salted hash.
# We tonen enkel de eerste 12 tekens van de hash.
# De slim-image heeft geen "sqlite3"-programma, daarom gebruiken we de
# sqlite3-module van Python (python3 -c / python3 -).
# =====================================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/config.sh"

# Klein Python-programma dat de database uitleest (wordt via stdin doorgegeven)
PY_CODE='
import sqlite3, sys, os
pad = sys.argv[1]
if not os.path.exists(pad):
    print("   (database bestaat niet: " + pad + ")")
    sys.exit(0)
db = sqlite3.connect(pad)
rijen = db.execute("SELECT USERNAME, ACCOUNT_CREATED, LAST_LOGIN, NUM_LOGINS, HASH FROM USER_HASH").fetchall()
print("   %d gebruiker(s) met salted hash (tabel USER_HASH):" % len(rijen))
for naam, aangemaakt, laatste, aantal, h in rijen:
    print("   - %-18s aangemaakt %s  laatste login %-19s  logins %-3s hash %s..." % (naam, aangemaakt, laatste or "-", aantal, h[:12]))
v1 = db.execute("SELECT COUNT(*) FROM USER_PLAIN").fetchone()[0]
print("   %d gebruiker(s) in USER_PLAIN (v1-demo, wachtwoord in klare tekst = ONVEILIG)" % v1)
'

stap "Database van de venv-versie: ~/flask_data/login/users.db"
remote 'python3 - "$HOME/flask_data/login/users.db"' <<< "$PY_CODE"

stap "Database in container $CONTAINER_LOGIN (volume $VOLUME_LOGIN -> /app/data/users.db)"
if remote "sudo docker ps -q --filter name=^$CONTAINER_LOGIN\$" | grep -q .; then
    # docker exec -i: voer een commando uit IN de draaiende container, stdin doorgeven
    remote "sudo docker exec -i $CONTAINER_LOGIN python3 - /app/data/users.db" <<< "$PY_CODE"
else
    echo "   container $CONTAINER_LOGIN draait niet"
fi
