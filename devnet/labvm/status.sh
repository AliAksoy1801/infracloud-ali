#!/bin/bash
# =====================================================================
# status.sh - Alles in één oogopslag
# Wat:   commit server vs GitHub, venv-processen en poorten, Docker
#        (images, containers, poorten, volumes), laatste logregels,
#        curl-test en aantal gebruikers in de database
# Waar:  op de LABVM (alles via SSH naar de CML-server)
# Start: bash labvm/status.sh
# Dit script wijzigt niets: het leest alleen.
# =====================================================================
# Bewust GEEN set -e: een statusscript moet alles tonen, ook als één onderdeel faalt.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/config.sh"

stap "1. Versie: commit op de server en op GitHub"
echo "Server : $(remote "git -C $REMOTE_REPO log --oneline -1" 2>&1)"
echo "GitHub : $(git ls-remote "$REPO_URL" "refs/heads/$BRANCH" | cut -c1-7)"

stap "2. venv-processen (ps) en luisterende poorten (ss -lntp)"
remote 'for A in flask_app flask_app_login; do
  F=$HOME/flask_run/$A.pid
  if [ -f $F ] && kill -0 $(cat $F) 2>/dev/null; then ps -o pid,etime,cmd -p $(cat $F) | tail -1 | sed "s/^/  [$A] /";
  else echo "  [$A] draait niet via venv"; fi
done'
remote "sudo ss -lntp | grep -E 'State|:($PORT_APP|$PORT_LOGIN) '"

stap "3. Docker: images, containers, poorten, volumes"
remote "sudo docker images | grep -E 'REPOSITORY|flask-app'"
echo
remote "sudo docker ps -a --filter name=flask-app --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'"
echo
for C in $CONTAINER_APP $CONTAINER_LOGIN; do
    echo "docker port $C: $(remote "sudo docker port $C 2>/dev/null" | tr '\n' ' ')"
done
echo
remote "sudo docker volume ls"

stap "4. Laatste 10 logregels per app"
for A in flask_app flask_app_login; do
    echo "--- venv-log ~/flask_run/$A.log"
    remote "tail -n 10 \$HOME/flask_run/$A.log 2>/dev/null || echo '  (geen logbestand)'"
done
for C in $CONTAINER_APP $CONTAINER_LOGIN; do
    echo "--- docker logs --tail 10 $C"
    remote "sudo docker logs --tail 10 $C 2>&1 || true"
done

stap "5. curl-test (HTTP-statuscode, 200 = OK)"
remote "curl -s -m 10 -o /dev/null -w 'flask_app       :$PORT_APP  -> HTTP %{http_code}\n' http://localhost:$PORT_APP/"
remote "curl -s -m 10 -o /dev/null -w 'flask_app_login :$PORT_LOGIN  -> HTTP %{http_code}\n' http://localhost:$PORT_LOGIN/"
remote "curl -s -m 10 http://localhost:$PORT_APP/ | grep -o 'Versie [0-9]*' | head -1"

stap "6. Aantal gebruikers in de login-database"
TEL='import sqlite3,sys,os
p=sys.argv[1]
print(sqlite3.connect(p).execute("SELECT COUNT(*) FROM USER_HASH").fetchone()[0] if os.path.exists(p) else "geen database")'
echo "venv   (~/flask_data/login/users.db): $(remote 'python3 - $HOME/flask_data/login/users.db' <<< "$TEL")"
echo "Docker (volume $VOLUME_LOGIN)       : $(remote "sudo docker exec -i $CONTAINER_LOGIN python3 - /app/data/users.db 2>/dev/null || echo 'container draait niet'" <<< "$TEL")"
