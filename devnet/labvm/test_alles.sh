#!/bin/bash
# =====================================================================
# test_alles.sh - ALLES testen met één script (alleen controleren, niets wijzigen)
# Waar:    OP DE SERVER ubuntu-te (geen SSH nodig) of op de LABVM/laptop (via SSH)
# Starten op ubuntu-te:  cd ~/infracloud-ali/devnet && git pull && bash labvm/test_alles.sh
#          Het script ziet zelf dat het op de server draait (IP 10.123.0.254 is van deze machine).
# Starten op LABVM: bash labvm/test_alles.sh
#          DevNet-sandbox: SERVER_IP=10.10.20.171 SSH_PORT=2222 bash labvm/test_alles.sh
#          Schoollab met extern IP: EXT_IP=<extern IP router-1> bash labvm/test_alles.sh
# Wat:     1) SSH  2) versie server = GitHub  3) containers (healthy, niet root, restart)
#          4) volume + database  5) apps op de server  6) extern via de router (NAT)
#          7) login: juist wachtwoord 200, fout wachtwoord 401
# Elke test geeft OK of NIET OK. Op het einde: score en exitcode (0 = alles OK).
# Wat dit script NIET kan: de test vanaf de Alpine-client (daar moet je inloggen).
#          Doe die met de hand: wget -qO- http://10.123.0.254:5050/ | grep Versie
# =====================================================================
set -e
cd "$(dirname "$0")/.."
source labvm/config.sh

# Draaien we op de server zelf? "hostname -I" toont alle IP-adressen van deze machine.
OP_SERVER=nee
if hostname -I 2>/dev/null | grep -qw "10.123.0.254"; then
    OP_SERVER=ja
    # remote() uit config.sh vervangen: het commando gewoon HIER uitvoeren in plaats van via SSH
    remote() { bash -c "$*"; }
    SERVER_IP=127.0.0.1
fi

# Extern IP van router-1: zelf invullen met EXT_IP=..., anders:
# als we via de router SSH'en (SERVER_IP is niet het interne IP), is SERVER_IP het externe IP.
if [ -z "$EXT_IP" ] && [ "$OP_SERVER" = nee ] && [ "$SERVER_IP" != "10.123.0.254" ]; then
    EXT_IP="$SERVER_IP"
fi

GOED=0
FOUT=0
# check "omschrijving" "verwacht" "werkelijk": vergelijkt en telt OK / NIET OK.
# (de vergelijking staat in een if, dus set -e stopt het script niet bij een NIET OK)
check() {
    if [ "$3" = "$2" ]; then
        printf "  OK      %-45s %s\n" "$1" "$3"
        GOED=$((GOED + 1))
    else
        printf "  NIET OK %-45s verwacht: %s  gekregen: %s\n" "$1" "$2" "$3"
        FOUT=$((FOUT + 1))
    fi
}
# http URL [curl-opties]: geeft alleen de HTTP-statuscode (000 = niet bereikbaar)
http() {
    local url="$1"; shift
    curl -s -m 10 -o /dev/null -w "%{http_code}" "$@" "$url" || true
}

stap "1. SSH naar de server (zonder wachtwoord)"
if [ "$OP_SERVER" = ja ]; then
    echo "  info    dit script draait OP de server $(hostname) -> geen SSH nodig"
    check "sudo zonder wachtwoord (nodig voor docker)" "ja" "$(sudo -n true 2>/dev/null && echo ja || echo nee)"
elif remote true 2>/dev/null; then
    check "SSH met sleutel naar $SERVER (poort $SSH_PORT)" "ja" "ja"
else
    check "SSH met sleutel naar $SERVER (poort $SSH_PORT)" "ja" "nee"
    echo "Zonder SSH kan de rest niet getest worden. Is de VPN/het lab aan?"
    exit 1
fi

stap "2. Versie: commit op de server = commit op GitHub"
SERVER_COMMIT=$(remote "git -C $REMOTE_REPO rev-parse HEAD" 2>/dev/null || echo "geen-repo")
GITHUB_COMMIT=$(git ls-remote "$REPO_URL" "refs/heads/$BRANCH" | cut -f1)
check "server-commit = GitHub ($BRANCH)" "${GITHUB_COMMIT:0:7}" "${SERVER_COMMIT:0:7}"

stap "3. Docker-containers"
for C in "$CONTAINER_APP" "$CONTAINER_LOGIN"; do
    # docker inspect --format: één waarde uit de container-instellingen halen
    INFO=$(remote "sudo docker inspect --format '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{end}} {{.Config.User}} {{.HostConfig.RestartPolicy.Name}}' $C" 2>/dev/null || echo "bestaat-niet - - -")
    read -r STATUS HEALTH USER RESTART <<< "$INFO"
    check "$C draait" "running" "$STATUS"
    check "$C HEALTHCHECK" "healthy" "$HEALTH"
    check "$C gebruiker (niet root)" "appuser" "$USER"
    check "$C restart-policy" "unless-stopped" "$RESTART"
done

stap "4. Persistente database (named volume)"
VOL=$(remote "sudo docker volume ls -q --filter name=^${VOLUME_LOGIN}\$" 2>/dev/null || true)
check "volume $VOLUME_LOGIN bestaat" "$VOLUME_LOGIN" "$VOL"
MOUNT=$(remote "sudo docker inspect --format '{{range .Mounts}}{{.Name}}:{{.Destination}}{{end}}' $CONTAINER_LOGIN" 2>/dev/null || true)
check "volume gekoppeld op /app/data" "$VOLUME_LOGIN:/app/data" "$MOUNT"
DB=$(remote "sudo docker exec $CONTAINER_LOGIN test -f /app/data/users.db && echo ja || echo nee" 2>/dev/null || echo nee)
check "users.db staat in het volume" "ja" "$DB"

stap "5. Apps op de server zelf (localhost en intern IP 10.123.0.254)"
check "flask_app       localhost:$PORT_APP" "200" "$(remote "curl -s -m 5 -o /dev/null -w '%{http_code}' http://localhost:$PORT_APP/" || echo 000)"
check "flask_app_login localhost:$PORT_LOGIN/login" "200" "$(remote "curl -s -m 5 -o /dev/null -w '%{http_code}' http://localhost:$PORT_LOGIN/login" || echo 000)"
check "flask_app       10.123.0.254:$PORT_APP" "200" "$(remote "curl -s -m 5 -o /dev/null -w '%{http_code}' http://10.123.0.254:$PORT_APP/" || echo 000)"
VERSIE=$(remote "curl -s -m 5 http://localhost:$PORT_APP/ | grep -o 'Versie [0-9]*'" || true)
echo "  info    versie op de server: ${VERSIE:-onbekend}"

stap "6. Extern via router-1 (Static PAT)"
if [ -n "$EXT_IP" ]; then
    check "flask_app       $EXT_IP:$EXT_PORT_APP" "200" "$(http "http://$EXT_IP:$EXT_PORT_APP/")"
    check "flask_app_login $EXT_IP:$EXT_PORT_LOGIN/login" "200" "$(http "http://$EXT_IP:$EXT_PORT_LOGIN/login")"
    EXT_VERSIE=$(curl -s -m 10 "http://$EXT_IP:$EXT_PORT_APP/" | grep -o 'Versie [0-9]*' || true)
    check "extern dezelfde versie als op de server" "$VERSIE" "$EXT_VERSIE"
    LOGIN_URL="http://$EXT_IP:$EXT_PORT_LOGIN"
elif [ "$OP_SERVER" = ja ]; then
    echo "  OVERGESLAGEN: vanaf de server zelf kan je het externe IP van de router niet testen."
    echo "  De router stuurt verkeer van binnen naar zijn eigen externe IP niet terug naar binnen"
    echo "  (geen 'hairpin NAT'). Test extern vanaf de LABVM/laptop: curl http://<EXT-IP>:$EXT_PORT_APP"
    LOGIN_URL="http://localhost:$PORT_LOGIN"
else
    echo "  OVERGESLAGEN: geen extern IP. Start met EXT_IP=<IP Ethernet0/0 van router-1>"
    LOGIN_URL="http://$SERVER_IP:$PORT_LOGIN"
fi

stap "7. Login-test ($LOGIN_URL): nieuwe gebruiker, juist en fout wachtwoord"
TESTUSER="testalles_$RANDOM"
PW="Test123!"
check "signup v2 (salted hash)" "200" "$(http "$LOGIN_URL/signup/v2" -X POST --form-string "username=$TESTUSER" --form-string "password=$PW")"
check "login juist wachtwoord" "200" "$(http "$LOGIN_URL/login/v2" -X POST --form-string "username=$TESTUSER" --form-string "password=$PW")"
check "login fout wachtwoord" "401" "$(http "$LOGIN_URL/login/v2" -X POST --form-string "username=$TESTUSER" --form-string "password=fout")"

stap "RESULTAAT"
echo "  $GOED OK, $FOUT NIET OK"
echo "  Nog met de hand: Alpine-client -> wget -qO- http://10.123.0.254:5050/ | grep Versie"
[ "$FOUT" -eq 0 ]
