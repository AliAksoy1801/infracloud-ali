#!/usr/bin/env bash
# Testscript voor flask_app_login (curl), zoals in de les. De app moet draaien.
# Waar:     overal waar curl staat (LABVM, CML-server). De Alpine-client heeft geen curl.
# Gebruik:  bash test_script_flask_app_login.sh [host] [poort]
#           bv. bash test_script_flask_app_login.sh 10.123.0.254 5051
# Let op:   dit script wist GEEN gebruikers meer (vroeger: /delete/all),
#           zodat de persistente database intact blijft.
# set -e: stop meteen als de app niet bereikbaar is (curl geeft dan een foutcode).
# Een 401 bij een fout wachtwoord is GEEN fout voor curl, dus test 5 loopt gewoon.
set -e
HOST="${1:-127.0.0.1}"
PORT="${2:-5051}"
URL="http://$HOST:$PORT"
INSECURE_USER="testv1_$RANDOM"
SECURE_USER="testv2_$RANDOM"
PW="123456789"

echo "1) Nieuwe gebruiker v1 (wachtwoord in klare tekst, ONVEILIG)"
curl -s -X POST -F "username=$INSECURE_USER" -F "password=$PW" "$URL/signup/v1"
echo "2) Login v1"
curl -s -X POST -F "username=$INSECURE_USER" -F "password=$PW" "$URL/login/v1"

echo "3) Nieuwe gebruiker v2 (salted hash, VEILIG)"
curl -s -X POST -F "username=$SECURE_USER" -F "password=$PW" "$URL/signup/v2"
echo "4) Login v2 met juist wachtwoord   (verwacht: successful, HTTP 200)"
curl -s -w "   -> HTTP %{http_code}\n" -X POST -F "username=$SECURE_USER" -F "password=$PW" "$URL/login/v2"
echo "5) Login v2 met fout wachtwoord    (verwacht: Invalid, HTTP 401)"
curl -s -w "   -> HTTP %{http_code}\n" -X POST -F "username=$SECURE_USER" -F "password=fout" "$URL/login/v2"
