#!/bin/bash
# =====================================================================
# vraag4_poort_vrijmaken.sh - Evaluatievraag 4 in één script:
#   de poort van een venv-app (flask_app, 5050) vrijmaken voor Docker
#   ZONDER de andere app (flask_app_login, 5051) te onderbreken,
#   en daarna de beginsituatie herstellen.
# Waar:    op de server ubuntu-te
# Starten: cd ~/infracloud-ali/devnet && bash server/vraag4_poort_vrijmaken.sh demo
#          bash server/vraag4_poort_vrijmaken.sh docker         (na de demo: apps weer in Docker; "herstel" mag ook)
#          (zonder woord = demo; "herstel" = hetzelfde als --docker-terug)
#          bash server/vraag4_poort_vrijmaken.sh --snel          (zonder pauzes)
#          bash server/vraag4_poort_vrijmaken.sh --docker-terug  (achteraf: apps weer in Docker)
# Stappen: 0) beginsituatie: beide apps in venv
#          1) PID en proces controleren VÓÓR het stoppen
#          2) alleen flask_app stoppen
#          3) poort 5050 vrij? (ss)
#          4) tweede app getest: zelfde PID, HTTP 200
#          5) Docker-container op poort 5050
#          6) beginsituatie herstellen
# =====================================================================
set -e
cd "$(dirname "$0")/.."
RUN="$HOME/flask_run"

# Pauze tussen de stappen, zodat je kan uitleggen (overslaan met --snel)
pauze() {
    if [ "$1" != "--snel" ] && [ -t 0 ]; then
        read -r -p "   ... druk Enter voor de volgende stap " _
    fi
}
stap() {
    echo
    echo "=================================================================="
    echo "$1"
    echo "=================================================================="
}
# toon "commando": laat het commando zien en voert het daarna uit
toon() {
    echo "\$ $1"
    bash -c "$1" || true
}
# pid_op_poort 5051: geeft de PID van het proces dat op die poort luistert
pid_op_poort() {
    sudo ss -lntp | grep ":$1 " | grep -o "pid=[0-9]*" | head -1 | cut -d= -f2
}

# "demo" = gewone demo met pauzes (eerste woord wegnemen, de rest blijft, bv. --snel)
if [ "$1" = "demo" ]; then
    shift
fi

# --- Extra: na de demo de apps terug in Docker zetten ---
if [ "$1" = "--docker-terug" ] || [ "$1" = "herstel" ] || [ "$1" = "docker" ]; then
    stap "Terug naar Docker: venv-apps stoppen, containers weer starten"
    bash server/stop_venv.sh flask_app
    bash server/stop_venv.sh flask_app_login
    sudo docker start flask-app flask-app-login
    sleep 3
    toon "sudo docker ps --format '{{.Names}}  {{.Status}}  {{.Ports}}'"
    exit 0
fi

stap "0. Beginsituatie: beide apps draaien in een venv"
# Draaien de apps nog in Docker? Dan zijn de poorten bezet door docker-proxy.
# docker STOP (niet rm): de containers blijven bestaan voor --docker-terug.
for C in flask-app flask-app-login; do
    if [ -n "$(sudo docker ps -q --filter "name=^${C}$" 2>/dev/null)" ]; then
        echo "Container $C draait nog -> docker stop (voor deze demo)"
        sudo docker stop "$C" >/dev/null
    fi
done
for APP in flask_app flask_app_login; do
    if [ -f "$RUN/$APP.pid" ] && kill -0 "$(cat "$RUN/$APP.pid")" 2>/dev/null; then
        echo "$APP draait al in de venv (PID $(cat "$RUN/$APP.pid"))"
    else
        bash server/start_venv.sh "$APP"
    fi
done
sleep 2
toon "sudo ss -lntp | grep -E ':505[01] '"
pauze "$1"

stap "1. PID en proces controleren VÓÓR het stoppen (stop ik het juiste proces?)"
PID_APP=$(cat "$RUN/flask_app.pid")
PID_LOGIN_VOOR=$(pid_op_poort 5051)
toon "cat $RUN/flask_app.pid"
toon "ps -p $PID_APP -o pid,cmd"
toon "sudo ss -lntp | grep ':5050 '"
if [ "$(pid_op_poort 5050)" = "$PID_APP" ]; then
    echo "OK: PID-bestand ($PID_APP) = proces op poort 5050"
else
    echo "LET OP: PID-bestand ($PID_APP) is NIET het proces op poort 5050 -> niet stoppen!"
    exit 1
fi
echo "PID van de login-app (poort 5051) vóór de wijziging: $PID_LOGIN_VOOR"
pauze "$1"

stap "2. ALLEEN flask_app stoppen (enkel de PID uit flask_app.pid)"
toon "bash server/stop_venv.sh flask_app"
pauze "$1"

stap "3. Is poort 5050 vrij?"
echo "\$ sudo ss -lntp | grep ':5050 '"
if sudo ss -lntp | grep -q ":5050 "; then
    echo "NIET OK: poort 5050 is nog bezet"
    exit 1
else
    echo "(geen uitvoer) -> OK: poort 5050 is vrij"
fi
pauze "$1"

stap "4. De tweede app (flask_app_login) testen: niet onderbroken?"
CODE=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:5051/login || true)
PID_LOGIN_NA=$(pid_op_poort 5051)
echo "\$ curl -s -o /dev/null -w '%{http_code}' localhost:5051/login  ->  $CODE"
toon "sudo ss -lntp | grep ':5051 '"
if [ "$CODE" = "200" ] && [ "$PID_LOGIN_NA" = "$PID_LOGIN_VOOR" ]; then
    echo "OK: HTTP 200 en zelfde PID ($PID_LOGIN_VOOR) -> login-app is NIET onderbroken"
else
    echo "NIET OK: HTTP $CODE, PID voor $PID_LOGIN_VOOR / na $PID_LOGIN_NA"
fi
pauze "$1"

stap "5. Docker-container op de vrije poort 5050"
# Aparte naam test-app: de echte container flask-app blijft (gestopt) bestaan
toon "sudo docker rm -f test-app 2>/dev/null; sudo docker run -d --name test-app -p 5050:5050 flask-app-image"
sleep 3
toon "sudo ss -lntp | grep ':5050 '"
toon "curl -s localhost:5050 | grep -o 'Versie [0-9]*'"
toon "curl -s -o /dev/null -w 'login-app (venv) nog steeds: HTTP %{http_code}\n' localhost:5051/login"
pauze "$1"

stap "6. Beginsituatie herstellen (container weg, flask_app weer in venv)"
toon "sudo docker rm -f test-app"
toon "bash server/start_venv.sh flask_app"
sleep 2
toon "sudo ss -lntp | grep -E ':505[01] '"
toon "curl -s localhost:5050 | grep -o 'Versie [0-9]*'"
toon "curl -s -o /dev/null -w 'login-app: HTTP %{http_code}\n' localhost:5051/login"
echo
echo "Klaar: beide apps draaien weer in de venv, zoals bij de start."
echo "Login-app PID: vóór $PID_LOGIN_VOOR, nu $(pid_op_poort 5051) (zelfde = nooit onderbroken)."
echo "Apps terug in Docker zetten: bash ~/infracloud-ali/devnet/server/vraag4_poort_vrijmaken.sh herstel"
