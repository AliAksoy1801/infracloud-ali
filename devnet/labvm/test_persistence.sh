#!/bin/bash
# =====================================================================
# test_persistence.sh - Bewijs dat de login-database een nieuwe deployment overleeft
# Wat:   DEEL A (docker rm): account aanmaken -> deploy_docker.sh (container wordt
#                 verwijderd en opnieuw gemaakt) -> inloggen werkt nog = persistent
#        DEEL B (docker volume rm): backup -> container + volume verwijderen ->
#                 account is weg -> backup terugzetten -> account is terug
# Waar:  op de LABVM (via SSH naar de CML-server)
# Start: bash labvm/test_persistence.sh        (alleen deel A)
#        bash labvm/test_persistence.sh --volume (deel A + deel B)
# Deel B is het ENIGE moment waarop het volume verwijderd wordt, en er wordt
# eerst een backup gemaakt die daarna wordt teruggezet.
# =====================================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/config.sh"

GEBRUIKER="persist_$(date +%H%M%S)"
WACHTWOORD="Persist123!"
URL="http://localhost:$PORT_LOGIN"

# login: geeft de HTTP-code van een login-poging (200 = gelukt, 401 = mislukt)
login() {
    remote "curl -s -o /dev/null -w '%{http_code}' -X POST -F username=$GEBRUIKER -F password=$WACHTWOORD $URL/login/v2"
}

stap "A1. Account $GEBRUIKER aanmaken in de container"
remote "curl -s -X POST -F username=$GEBRUIKER -F password=$WACHTWOORD $URL/signup/v2"
echo "Login vóór de nieuwe deployment: HTTP $(login)"
remote "sudo docker ps --filter name=$CONTAINER_LOGIN --format 'Container-ID vooraf: {{.ID}}  ({{.Status}})'"

stap "A2. Nieuwe deployment (container wordt verwijderd en opnieuw aangemaakt)"
bash "$SCRIPT_DIR/deploy_docker.sh" > /tmp/deploy_persist.log 2>&1 && echo "deploy_docker.sh OK (log: /tmp/deploy_persist.log)"
remote "sudo docker ps --filter name=$CONTAINER_LOGIN --format 'Container-ID achteraf: {{.ID}}  ({{.Status}})'"

stap "A3. Inloggen na de nieuwe deployment"
CODE=$(login)
if [ "$CODE" = "200" ]; then
    echo "OK: HTTP 200 -> account bestaat nog: de data staat in het volume, niet in de container"
else
    echo "NIET OK: HTTP $CODE"; exit 1
fi
echo "--- docker volume ls"
remote "sudo docker volume ls"
echo "--- docker volume inspect $VOLUME_LOGIN"
remote "sudo docker volume inspect $VOLUME_LOGIN"

[ "$1" = "--volume" ] || { echo; echo "Klaar (deel A). Deel B: bash labvm/test_persistence.sh --volume"; exit 0; }

# ---------------------------------------------------------------------
stap "B1. Backup van de database (docker cp container -> server)"
BACKUP='$HOME/flask_backups/users_voor_volume_rm.db'
remote "sudo docker cp $CONTAINER_LOGIN:/app/data/users.db $BACKUP && ls -l $BACKUP"

stap "B2. Container EN volume verwijderen (docker rm + docker volume rm)"
remote "sudo docker rm -f $CONTAINER_LOGIN && sudo docker volume rm $VOLUME_LOGIN"
remote "sudo docker volume ls"

stap "B3. Opnieuw deployen: Docker maakt een NIEUW, leeg volume"
bash "$SCRIPT_DIR/deploy_docker.sh" > /tmp/deploy_persist2.log 2>&1 && echo "deploy_docker.sh OK"
echo "Login na volume rm: HTTP $(login)   (verwacht 401: de data is weg)"

stap "B4. Backup terugzetten in het volume en container herstarten"
# docker cp maakt het bestand eigendom van root -> eigenaar terugzetten naar appuser (UID 10001)
remote "sudo docker cp $BACKUP $CONTAINER_LOGIN:/app/data/users.db \\
    && sudo docker exec -u root $CONTAINER_LOGIN chown 10001:10001 /app/data/users.db \\
    && sudo docker restart $CONTAINER_LOGIN"
sleep 3
CODE=$(login)
if [ "$CODE" = "200" ]; then
    echo "OK: HTTP 200 -> backup teruggezet, account $GEBRUIKER is terug"
else
    echo "NIET OK: HTTP $CODE"; exit 1
fi
