# TESTRESULTATEN

Legende: **OK** = getest en geslaagd · **NIET OK** = getest en mislukt · **TE DOEN** = nog uit te voeren in het CML-lab.

Testomgeving 15/12/2026 (Claude Code): Windows-laptop, Python 3.14 in een venv, git-bash.
De CML-server (10.123.0.254) was niet bereikbaar en Docker Desktop kon niet starten (geen WSL),
daarom staan de server-, Docker- en netwerktests nog op **TE DOEN**. Vul de kolom "werkelijk" in tijdens het lab.

## A. Lokaal (venv) – uitgevoerd

| # | Test | Commando | Verwacht | Werkelijk | Resultaat |
|---|---|---|---|---|---|
| A1 | flask_app start in venv | `python -u flask_app.py` | luistert op 0.0.0.0:5050 | gestart, HTTP 200 op `/health` | OK |
| A2 | Versienummer zichtbaar | `curl -s 127.0.0.1:5050 \| grep version` | `Versie 1` | `<p class="version" id="version">Versie 1</p>` | OK |
| A3 | Login-app start, maakt DB | `DATABASE_PATH=.../flask_data/login/users.db python -u flask_app_login.py` | users.db aangemaakt incl. map | map + `users.db` (20 kB) aangemaakt | OK |
| A4 | API v1/v2 + login geldig/ongeldig | `bash test_script_flask_app_login.sh 127.0.0.1 5051` | v2 juist 200, fout 401 | 200 / 401 | OK |
| A5 | Web-signup | `curl -X POST -d "username=demo_ali&password=…&confirm=…" :5051/signup` | 302 → /login | 302 → /login | OK |
| A6 | Web-login geldig | `curl -c cj -X POST -d … :5051/login` | 302 → /account, "Welkom, demo_ali!" | idem | OK |
| A7 | Web-login ongeldig | `curl -X POST -d "…password=fout" :5051/login` | "Ongeldige gebruikersnaam of wachtwoord." | idem | OK |
| A8 | Persistentie (venv) | app stoppen + herstarten met zelfde `DATABASE_PATH`, opnieuw inloggen | 302 → /account | 302 → /account | OK |
| A9 | Syntax van alle scripts | `for f in labvm/*.sh server/*.sh; do bash -n $f; done` | geen fouten | 11 x "syntax OK" | OK |
| A10 | set -e | `bash -c 'set -e; false; echo "dit zie je niet"'` | geen tekst, exitcode 1 | geen tekst | OK |

## B. CML-server – venv (TE DOEN)

| # | Test | Commando (LABVM) | Verwacht | Werkelijk | Resultaat |
|---|---|---|---|---|---|
| B1 | SSH zonder wachtwoord | `ssh -o BatchMode=yes cisco@10.123.0.254 hostname` | hostname | | TE DOEN |
| B2 | sudo zonder wachtwoord | `ssh cisco@10.123.0.254 'sudo -n true' && echo OK` | OK | | TE DOEN |
| B3 | Internet op server | `ssh cisco@10.123.0.254 'ping -c 3 8.8.8.8; curl -I https://github.com'` | 0% loss, HTTP 200 | | TE DOEN |
| B4 | deploy_venv.sh | `bash labvm/deploy_venv.sh` | 2x HTTP 200, commit = GitHub | | TE DOEN |
| B5 | 2de uitvoering | `bash labvm/deploy_venv.sh` | geen fout | | TE DOEN |
| B6 | prep_venv 2de keer | `ssh … 'bash ~/infracloud-ali/devnet/server/prep_venv.sh'` | "already satisfied" | | TE DOEN |
| B7 | Eén app stoppen | `ssh … 'bash ~/infracloud-ali/devnet/server/stop_venv.sh flask_app'` + curl :5051 | 5051 blijft 200 | | TE DOEN |

## C. CML-server – Docker (TE DOEN)

| # | Test | Commando (LABVM) | Verwacht | Werkelijk | Resultaat |
|---|---|---|---|---|---|
| C1 | deploy_docker.sh | `bash labvm/deploy_docker.sh` | 2 containers Up, 2x HTTP 200 | | TE DOEN |
| C2 | 2de uitvoering | `bash labvm/deploy_docker.sh` | "bestaat -> stoppen en verwijderen", geen fout | | TE DOEN |
| C3 | Persistentie (docker rm) | `bash labvm/test_persistence.sh` | login na redeploy HTTP 200 | | TE DOEN |
| C4 | volume rm + restore | `bash labvm/test_persistence.sh --volume` | 401 na volume rm, 200 na restore | | TE DOEN |
| C5 | Database tonen | `bash labvm/show_db.sh` | gebruikers + verkorte hash | | TE DOEN |
| C6 | Status | `bash labvm/status.sh` | 6 blokken, 2x HTTP 200 | | TE DOEN |

## D. Netwerk (TE DOEN – zelf uitvoeren)

| # | Test | Commando | Verwacht | Werkelijk | Resultaat |
|---|---|---|---|---|---|
| D1 | Server localhost | `ssh cisco@10.123.0.254 'curl -s -o /dev/null -w "%{http_code}" localhost:5050'` | 200 | | TE DOEN |
| D2 | Interne client (Alpine) | `curl -s 10.123.0.254:5050 \| grep Versie` en `curl -s -o /dev/null -w "%{http_code}" 10.123.0.254:5051/login` | Versie 1 / 200 | | TE DOEN |
| D3 | Externe client flask_app | `curl -s http://<EXT-IP>:50505 \| grep Versie` | Versie 1 | | TE DOEN |
| D4 | Externe client login | `bash flask_app_login/test_script_flask_app_login.sh <EXT-IP> 50506` | 200 / 401 | | TE DOEN |
| D5 | NAT-tabel | router: `show ip nat translations` | static 50505/50506 + dynamische regels | | TE DOEN |
| D6 | Update Versie 2 | edit + `git push` + `bash labvm/deploy_docker.sh`, dan D3 | Versie 2, login werkt nog | | TE DOEN |
