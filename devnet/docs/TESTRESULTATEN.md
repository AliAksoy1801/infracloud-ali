# TESTRESULTATEN

Legende: **OK** = getest en geslaagd · **NIET OK** = getest en mislukt · **TE DOEN** = nog zelf uit te voeren.

Testomgevingen op 15/12/2026:
- **A. Lokaal:** Windows-laptop, Python 3.14 in een venv, Git Bash.
- **B–D. Cisco DevNet CML-sandbox** (CML 2.7.2, 10.10.20.161), lab "Flask Deploy Ali (venv + Docker)":
  router-1 extern `10.10.20.171` (Ethernet0/0), server ubuntu-te `10.123.0.254` (Ubuntu 24.04, Python 3.12.3),
  externe client = mijn pc via VPN (`192.168.254.11`). Scripts gestart vanaf de pc met
  `SERVER_IP=10.10.20.171 SSH_PORT=2222` (SSH via Static PAT 2222 → 10.123.0.254:22). Details: [SANDBOX.md](SANDBOX.md).

## A. Lokaal (venv)

| # | Test | Commando | Verwacht | Werkelijk | Resultaat |
|---|---|---|---|---|---|
| A1 | flask_app start in venv | `python -u flask_app.py` | luistert op 0.0.0.0:5050 | HTTP 200 op `/health` | OK |
| A2 | Versienummer zichtbaar | `curl -s 127.0.0.1:5050 \| grep version` | `Versie 1` | `Versie 1` | OK |
| A3 | Login-app maakt DB | `DATABASE_PATH=…/flask_data/login/users.db python -u flask_app_login.py` | map + users.db aangemaakt | aangemaakt (20 kB) | OK |
| A4 | Web-login geldig / ongeldig | `curl -X POST -d … :5051/login` | 302 → /account / "Ongeldige…" | idem | OK |
| A5 | Persistentie venv | app herstarten met zelfde `DATABASE_PATH` | login blijft werken | 302 → /account | OK |
| A6 | set -e | `bash -c 'set -e; false; echo "dit zie je niet"'` | geen tekst, exitcode 1 | geen tekst, exitcode 1 | OK |

## B. CML-server – venv

| # | Test | Commando (pc) | Verwacht | Werkelijk | Resultaat |
|---|---|---|---|---|---|
| B1 | SSH zonder wachtwoord | `ssh -p 2222 -o BatchMode=yes cisco@10.10.20.171 hostname` | hostname | `ubuntu-te` | OK |
| B2 | sudo zonder wachtwoord | `… 'sudo -n true' && echo OK` | OK | `sudo-ok` | OK |
| B3 | 1ste deploy_venv.sh | `bash labvm/deploy_venv.sh` | 2x HTTP 200, commit = GitHub | git clone, venvs gemaakt, PID 6177/6233, 2x HTTP 200, `Versie 1`, commit 725f35e = GitHub | OK |
| B4 | set -e in de praktijk | 1ste poging deploy_venv.sh | script stopt bij een fout | stopte bij `apt-get update` (kapotte Docker-bron van cloud-init); apps niet gestart | OK (gedrag zoals bedoeld) |
| B5 | 2de uitvoering | `bash labvm/deploy_venv.sh` | geen fout | exit 0; "Requirement already satisfied"; oude PID's netjes gestopt, nieuwe 7084/7140 | OK |
| B6 | Poort vrij na stop | `stop_venv.sh` | "poort … is vrij" | `flask_app gestopt, poort 5050 is vrij` | OK |

## C. CML-server – Docker

| # | Test | Commando (pc) | Verwacht | Werkelijk | Resultaat |
|---|---|---|---|---|---|
| C1 | prep_docker.sh | (stap 1 van deploy_docker.sh) | docker.io geïnstalleerd, hello-world | "Docker ontbreekt -> docker.io installeren", hello-world OK | OK |
| C2 | 1ste deploy_docker.sh | `bash labvm/deploy_docker.sh` | 2 containers Up, 2x HTTP 200 | images 203 MB / 198 MB; "bestaat nog niet"; 2x Up; 2x HTTP 200; commit = GitHub | OK |
| C3 | 2de uitvoering | `bash labvm/deploy_docker.sh` | geen fout, oude containers vervangen | exit 0; backup `users_docker_20261215_215008.db`; "bestaat -> stoppen en verwijderen"; 15 lagen CACHED | OK |
| C4 | Persistentie (docker rm) | `bash labvm/test_persistence.sh` | login na redeploy 200 | container-ID 123df330214f → 9d9a472e7ebb, login HTTP 200 | OK |
| C5 | volume rm + restore | `bash labvm/test_persistence.sh --volume` | 401 na volume rm, 200 na restore | 401 na `docker volume rm`, 200 na `docker cp` backup + restart | OK |
| C6 | Volume tonen | `docker volume ls` / `inspect` | flask_login_data | Mountpoint `/var/lib/docker/volumes/flask_login_data/_data` | OK |
| C7 | Database tonen | `bash labvm/show_db.sh` | gebruikers + verkorte hash | `persist_225056 … logins 3 hash 21c86388483c...` | OK |
| C8 | Status | `bash labvm/status.sh` | 6 blokken, 2x HTTP 200 | exit 0, 2x HTTP 200, 1 gebruiker in volume | OK |
| C9 | Niet-root + HEALTHCHECK (16/12) | `bash labvm/deploy_docker.sh` | `(healthy)`, uid ≠ 0 | beide `Up … (healthy)`; `docker exec flask-app-login id` → `uid=10001(appuser)` | OK |
| C10 | Oude database als appuser | login oud account + `test_script…sh 10.10.20.171 50506` | 200 / 200 / 401 | oud account (uit de root-tijd) 200; nieuwe signup OK; fout wachtwoord 401; `users.db` eigenaar 10001 | OK |
| C11 | Persistentie als appuser | `bash labvm/test_persistence.sh --volume` | 200 / 401 / 200 | 200 na redeploy, 401 na volume rm, 200 na restore | OK |

## D. Netwerk en update

| # | Test | Commando | Verwacht | Werkelijk | Resultaat |
|---|---|---|---|---|---|
| D1 | Server localhost | `curl localhost:5050` / `:5051` (op server) | 200 | 200 / 200 | OK |
| D2 | Intern serveradres | `curl 10.123.0.254:5050` (op server) | Versie X | `Versie 2` (tijdens update-test), :5051/login 200 | OK |
| D3 | Router → server | router-1: `ping 10.123.0.254` | !!!!! | 100 % (5/5) | OK |
| D4 | Interne host → server | router-1: `telnet 10.123.0.254 5050 /source-interface Ethernet0/1` + `GET /health HTTP/1.0` (idem 5051) | HTTP 200 | 2x `HTTP/1.1 200 OK` `{"status":"ok"}` vanaf bron 10.123.0.1 | OK |
| D4b | Interne client Alpine | client-1 (10.123.0.253): `wget -qO- http://10.123.0.254:5050/ \| grep Versie` en `wget -S -O /dev/null http://10.123.0.254:5051/login` | Versie 1, 200 | `Versie 1`, "Called via IP Gateway: 10.123.0.253", `HTTP/1.1 200 OK` (curl staat niet op Alpine → wget) | OK |
| D5 | Externe client flask_app | pc: `curl http://10.10.20.171:50505` | Versie 1 | `Versie 1`, "Called via IP Gateway: 192.168.254.11" | OK |
| D6 | Externe client login | pc: `bash flask_app_login/test_script_flask_app_login.sh 10.10.20.171 50506` | 200 / 401 | juist wachtwoord HTTP 200, fout wachtwoord HTTP 401 | OK |
| D7 | NAT-tabel | router-1: `show ip nat translations \| include 505` | static 50505/50506 | `tcp 10.10.20.171:50505 10.123.0.254:5050 192.168.254.11:65476 …` | OK |
| D8 | Dynamic PAT (overload) | router-1: `show ip nat translations` | 10.123.0.254 → 10.10.20.171:poort | `udp 10.10.20.171:4802 10.123.0.254:56161 1.1.1.1:53` | OK |
| D9 | Update Versie 2 | edit + `git push` + `deploy_docker.sh` | extern Versie 2, login werkt | vóór: Versie 1 → na: `Versie 2`; commit 764fa00 = GitHub; login HTTP 200; 11 lagen CACHED | OK |
| D10 | Terug naar Versie 1 | idem | Versie 1 | `Versie 1`, commit 8b09e49 | OK |
| D11 | Internet op server | `curl -I https://github.com` | 200 | alleen via proxy-tunnel (sandbox heeft geen internet voor lab-nodes) | OK (via tunnel) |
| D12 | Alles in één script | `bash labvm/test_alles.sh` | 22 OK, exit 0 | 22 OK, 0 NIET OK, exit 0; met fout `EXT_IP`: 16 OK, 6 NIET OK, exit 1 | OK |
| D13 | Eén script op ubuntu-te | op server: `bash labvm/test_alles.sh` | 19 OK, exit 0 | 19 OK, 0 NIET OK, exit 0; extern overgeslagen (geen hairpin NAT: `curl 10.10.20.171:50505` vanaf server = 000) | OK |
| D14 | Vraag 4 in één script | op server: `bash server/vraag4_poort_vrijmaken.sh --snel` (2x) en `--docker-terug` | PID-check OK, 5050 vrij, login 200 zelfde PID, herstel | 1ste en 2de run exit 0; login-PID 40403 voor = na; `--docker-terug` → containers Up; daarna `test_alles.sh` 22 OK | OK |
| D15 | Vraag 8 in één script | op server: `bash server/vraag8_venv_python.sh --snel` (2x) | which/sys.executable = venv-pad | `/home/cisco/venvs/test_venv/bin/python` 2x OK; na deactivate `/usr/bin/python3`; test-venv opgeruimd; exit 0 (2x) | OK |
