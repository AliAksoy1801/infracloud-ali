# Automated Deployment of Flask Applications (venv + Docker)

Twee Flask-apps worden automatisch vanuit GitHub op een Linux-server in Cisco CML gezet:
eerst met **Python venv** (voormiddag), daarna met **Docker** (namiddag).
De login-database blijft bewaard bij elke nieuwe deployment.
Gebaseerd op [yroosel/sample_app](https://github.com/yroosel/sample_app) en
[yroosel/PythonExperiments/flask_app](https://github.com/yroosel/PythonExperiments/tree/main/flask_app).

| App | Wat doet ze | Poort server/container | Extern (router) |
|---|---|---|---|
| `flask_app` | Startpagina met **versienummer**, IP van de client, datum/tijd, kaart en weer | 5050 | 50505 |
| `flask_app_login` | Registreren, inloggen, accountpagina, wachtwoord wijzigen (SQLite, salted hash) | 5051 | 50506 |

## Mappenstructuur

```
devnet/
├── flask_app/               flask_app.py, templates/, static/,
│                            requirements.txt, Dockerfile, .dockerignore
├── flask_app_login/         flask_app_login.py, templates/, static/, requirements.txt,
│                            Dockerfile, .dockerignore, test_script_flask_app_login.sh
├── labvm/                   scripts die je op de LABVM start (via SSH naar de server)
│   ├── config.sh            ALLE instellingen: server-IP, gebruiker, repo, poorten, namen
│   ├── setup_ssh.sh         eenmalig: SSH-sleutel, inloggen zonder wachtwoord
│   ├── deploy_venv.sh       deployment met venv
│   ├── deploy_docker.sh     deployment met Docker
│   ├── status.sh            alles in één oogopslag
│   ├── test_alles.sh        ALLES testen met één script: 22 checks, OK / NIET OK + score
│   ├── show_db.sh           gebruikers in de database tonen (venv + container)
│   └── test_persistence.sh  bewijs dat accounts een nieuwe deployment overleven
├── server/                  scripts die op de CML-server draaien
│   ├── prep_venv.sh         software + mappen + venvs + dependencies
│   ├── start_venv.sh <app>  één app starten met nohup, PID bewaren
│   ├── vraag8_venv_python.sh      evaluatievraag 8 in één script (venv + juiste Python bewijzen)
│   ├── vraag4_poort_vrijmaken.sh  evaluatievraag 4 in één script (poort vrijmaken voor Docker)
│   ├── stop_venv.sh <app>   één app stoppen via het PID-bestand
│   └── prep_docker.sh       Docker installeren/controleren
├── router/router-1_nat.txt  Cisco IOS: NAT/PAT + controlecommando's
└── docs/                    UITLEG.md, DEMO_SPIEKBRIEF.md, TESTRESULTATEN.md
```

## Eenmalig voorbereiden (LABVM)

```bash
git clone https://github.com/AliAksoy1801/infracloud-ali.git
cd infracloud-ali/devnet
nano labvm/config.sh          # controleer SERVER_IP / SERVER_USER
bash labvm/setup_ssh.sh       # 1x het serverwachtwoord typen
```

## Installatie met venv (manueel, zoals in de les)

```bash
cd flask_app
python3 -m venv venv && source venv/bin/activate
python -m pip install -r requirements.txt
python flask_app.py                     # http://<ip>:5050
```
```bash
cd flask_app_login
python3 -m venv venv && source venv/bin/activate
python -m pip install -r requirements.txt
DATABASE_PATH=~/flask_data/login/users.db SECRET_KEY=iets-geheims python flask_app_login.py   # http://<ip>:5051
```

**Automatisch op de CML-server:** `bash labvm/deploy_venv.sh`

## Installatie met Docker (manueel)

```bash
cd flask_app
sudo docker build -t flask-app-image .
sudo docker run -d --restart unless-stopped --name flask-app -p 5050:5050 flask-app-image
cd ../flask_app_login
sudo docker build -t flask-app-login-image .
sudo docker run -d --restart unless-stopped --name flask-app-login -p 5051:5051 \
  -v flask_login_data:/app/data -e DATABASE_PATH=/app/data/users.db \
  -e SECRET_KEY="$(cat ~/flask_data/secret_key)" flask-app-login-image
```

**Automatisch op de CML-server:** `bash labvm/deploy_docker.sh`

## Persistente data

| | Waar staat `users.db`? | Waarom blijft het bestaan? |
|---|---|---|
| venv | `~/flask_data/login/users.db` op de server | buiten de repo-map: `git pull` raakt het niet aan |
| Docker | named volume `flask_login_data` → `/app/data` in de container | het volume leeft los van de container: `docker rm` wist het niet |

`DATABASE_PATH` (omgevingsvariabele) bepaalt het pad. `SECRET_KEY` staat in `~/flask_data/secret_key` op de server (chmod 600) en **nooit** in git.
Backups komen in `~/flask_backups/` (elke deployment maakt er een).

## Netwerk

```
externe client --> router-1 Ethernet0/0 (extern IP):50505 --Static PAT--> 10.123.0.254:5050
   --> Docker -p 5050:5050 --> container:5050 --> Flask (luistert op 0.0.0.0:5050)
```
Routerconfiguratie: [router/router-1_nat.txt](router/router-1_nat.txt).

## Testen

Alles in één keer (alleen controleren, wijzigt niets; exitcode 0 = alles OK):

```bash
# OP DE SERVER ubuntu-te (19 checks, extern wordt overgeslagen):
cd ~/infracloud-ali/devnet && git pull && bash labvm/test_alles.sh
# Op de LABVM (22 checks, ook extern via de router):
bash labvm/test_alles.sh
# DevNet-sandbox: SERVER_IP=10.10.20.171 SSH_PORT=2222 bash labvm/test_alles.sh
```

Apart:

```bash
bash labvm/status.sh
bash labvm/show_db.sh
bash labvm/test_persistence.sh
bash flask_app_login/test_script_flask_app_login.sh 10.123.0.254 5051
```
Resultaten: [docs/TESTRESULTATEN.md](docs/TESTRESULTATEN.md). DevNet-sandbox: [docs/SANDBOX.md](docs/SANDBOX.md). Uitleg bij alles: [docs/UITLEG.md](docs/UITLEG.md).
