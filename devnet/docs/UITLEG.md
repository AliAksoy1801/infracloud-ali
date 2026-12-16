# UITLEG – alles wat ik moet kunnen tonen en vertellen

> Waarden in deze tekst: server `cisco@10.123.0.254`, router `router-1`, buiten `Ethernet0/0`,
> binnen `Ethernet0/1`, netwerk `10.123.0.0/24`. **`<EXT-IP>`** (in mijn DevNet-sandbox: `10.10.20.171`) = IP van Ethernet0/0
> (zie `show ip interface brief`). **`<ALPINE-IP>`** = IP van de Alpine-client.
> Alle `labvm/...`-commando's start je in de map `~/infracloud-ali/devnet` op de LABVM.

---

## 1. Het project in 10 zinnen

1. Ik heb twee Flask-apps: `flask_app` (startpagina met versienummer, tijd, kaart, weer) en `flask_app_login` (registreren en inloggen met een SQLite-database).
2. De code staat op GitHub: `https://github.com/AliAksoy1801/infracloud-ali` (map `devnet`).
3. Vanaf de LABVM start ik één script; dat werkt via **SSH** op de Linux-server in CML.
4. De server haalt de code op met `git clone` (eerste keer) of `git pull` (daarna).
5. **Voormiddag (venv):** een preparation script installeert Python-tools, maakt per app een venv en installeert de pakketten uit `requirements.txt`; de apps draaien met `nohup` op de achtergrond.
6. **Namiddag (Docker):** elke app krijgt een Dockerfile; het script bouwt een image en start er een container van met `docker run -p`.
7. De login-database staat bij venv **buiten de repo-map** en bij Docker in een **named volume**, zodat accounts een nieuwe deployment overleven.
8. Router-1 doet **NAT/PAT**: de server kan naar internet (overload), en de apps zijn van buiten bereikbaar via **Static PAT** op poort 50505 en 50506.
9. Elk script stopt bij de eerste fout (`set -e`) en kan zonder problemen twee keer na elkaar draaien.
10. Met `status.sh`, `show_db.sh` en `test_persistence.sh` toon ik in één keer dat alles werkt.

---

## 2. Netwerkpad (ASCII-schema)

```
 EXTERNE CLIENT (laptop/LABVM)
   browser: http://<EXT-IP>:50505
        |
        v   bron = client-IP:random-poort, doel = <EXT-IP>:50505
 +------------------------- router-1 -------------------------+
 | Ethernet0/0  (ip nat outside)  IP = <EXT-IP>               |
 |   Static PAT:  <EXT-IP>:50505  -->  10.123.0.254:5050      |
 |                <EXT-IP>:50506  -->  10.123.0.254:5051      |
 | Ethernet0/1  (ip nat inside)   10.123.0.0/24               |
 +------------------------------------------------------------+
        |   doel = 10.123.0.254:5050
        v
 CML LINUX-SERVER 10.123.0.254
   Docker -p 5050:5050   (iptables DNAT naar de container)
        |   doel = 172.17.0.x:5050  (docker0-bridge)
        v
 CONTAINER flask-app   Flask luistert op 0.0.0.0:5050
 CONTAINER flask-app-login  0.0.0.0:5051  + volume flask_login_data -> /app/data

 Interne client (Alpine, <ALPINE-IP>) gaat RECHTSTREEKS naar 10.123.0.254:5050 (geen NAT).
 Uitgaand (server -> GitHub): bron 10.123.0.254 wordt door "overload" <EXT-IP>:poortX.
```

**Waarom 0.0.0.0 en niet 127.0.0.1?** 127.0.0.1 (localhost) is alleen bereikbaar vanuit hetzelfde
systeem. In een container is "hetzelfde systeem" de container zelf: Docker stuurt het verkeer via de
netwerkkaart van de container (172.17.0.x) binnen, en daar luistert een 127.0.0.1-app niet.
`0.0.0.0` = luister op **alle** netwerkkaarten, dus ook op die waar externe aanvragen binnenkomen.

---

## 3. Elk script, blok per blok

### `labvm/config.sh`
Alle instellingen op één plaats (server-IP, gebruiker, repo-URL, poorten, image-/container-namen) en twee hulpfuncties:
`remote "cmd"` = `ssh cisco@10.123.0.254 "cmd"` en `stap "titel"` = duidelijke titel in de output.
`REMOTE_REPO='$HOME/...'` staat tussen **enkele** aanhalingstekens: `$HOME` wordt pas op de server ingevuld.

### `labvm/setup_ssh.sh` (eenmalig)
1. `ssh-keygen` maakt een sleutelpaar (privé blijft op de LABVM, `.pub` gaat naar de server).
2. `ssh-copy-id` zet de publieke sleutel in `~/.ssh/authorized_keys` op de server (1x wachtwoord).
3. Test: inloggen zonder wachtwoord en `sudo -n true` (sudo zonder wachtwoord).

### `server/prep_venv.sh` (op de server)
1. `set -e`: stop bij de eerste fout.
2. Variabelen: mappen voor venvs, data, logs, backups.
3. Voor elk pakket (`git python3 python3-pip python3-venv`) controleert `dpkg -s` of het er is; alleen wat ontbreekt wordt met `apt-get install -y` geïnstalleerd.
4. `mkdir -p` maakt mappen (geen fout als ze bestaan).
5. Eenmalig een willekeurige `SECRET_KEY` in `~/flask_data/secret_key` (`chmod 600`).
6. Per app: venv maken als `~/venvs/<app>/bin/python` nog niet bestaat; daarna `python -m pip install -r requirements.txt`.
7. Toont per venv het pad van Python (`sys.executable`) en de Flask-versie.

**Tweede uitvoering:** pakketten → "Alle pakketten zijn al aanwezig"; mappen → `mkdir -p` doet niets; venv → "bestaat al" (niet opnieuw gemaakt); pip → "Requirement already satisfied" (alleen nieuwe/gewijzigde versies worden geïnstalleerd). Er gaat dus niets kapot en er is geen fout.

### `server/start_venv.sh <app>` (op de server)
1. Kiest de poort (5050 of 5051) bij de appnaam.
2. Draait de app al (PID-bestand + `kill -0`)? Dan niets doen.
3. Login-app: `DATABASE_PATH=~/flask_data/login/users.db` en `SECRET_KEY` uit het bestand.
4. `nohup ~/venvs/<app>/bin/python -u <app>.py > ~/flask_run/<app>.log 2>&1 < /dev/null &`
5. `echo $! > ~/flask_run/<app>.pid` – `$!` is de PID van het laatst gestarte achtergrondproces.
6. Na 2 s controle: leeft het proces nog? Zo niet: laatste logregels tonen en exit 1.

### `server/stop_venv.sh <app>` (op de server)
Leest de PID uit het PID-bestand, stuurt `kill` (SIGTERM), wacht max. 10 s, zo nodig `kill -9`, verwijdert het PID-bestand en controleert met `ss -lnt` of de poort vrij is. Alleen díe ene app stopt.

### `labvm/deploy_venv.sh` (op de LABVM)
| Blok | Waar draait het? | Wat |
|---|---|---|
| 1 SSH-test | lokaal → server | `hostname`, `whoami`, `sudo -n true` |
| 2 Code | server | git installeren indien nodig; `git clone` of `git pull --ff-only` |
| 3 Prep | server | `bash server/prep_venv.sh` (uit de net opgehaalde repo) |
| 4 Stoppen | server | backup `users.db` → `~/flask_backups/`; draaiende containers op 5050/5051 `docker stop`; `stop_venv.sh` voor beide apps |
| 5 Starten | server | `start_venv.sh` voor beide apps |
| 6 Testen | server + lokaal | `curl` (HTTP-code), "Versie X", `ss -lntp`; `git rev-parse HEAD` (server) vs `git ls-remote` (GitHub, lokaal) |

`remote 'bash -s' <<'EOF' ... EOF`: het stuk tekst tussen de EOF's wordt als script naar de server gestuurd. De quotes rond `'EOF'` zorgen dat `$HOME` enz. **op de server** ingevuld worden.

### `server/prep_docker.sh` (op de server, via `bash -s` gestuurd)
Mappen maken → `command -v git`/`command -v docker`, zo niet `apt-get install docker.io` → `systemctl enable --now docker` (starten + na reboot automatisch) → `docker info` en `docker run --rm hello-world` als bewijs → `SECRET_KEY` aanmaken als die nog niet bestaat.

### `labvm/deploy_docker.sh` (op de LABVM)
1. prep_docker.sh via SSH (de repo bestaat misschien nog niet, dus we sturen de lokale kopie).
2. `git clone` / `git pull`.
3. `docker build -t flask-app-image .../flask_app` en `-t flask-app-login-image`.
4. `stop_venv.sh` voor beide apps (poorten vrijmaken).
5. Backup `docker cp flask-app-login:/app/data/users.db ~/flask_backups/...`; dan per container: **bestaat hij** (`docker ps -aq --filter name=^naam$`)? → `docker stop` + `docker rm`. Bestaat hij niet → niets doen. Daardoor geen fout "name already in use" bij een tweede uitvoering.
6. `docker run -d --restart unless-stopped` voor beide; de login-app met `-v flask_login_data:/app/data`, `-e DATABASE_PATH=...` en `-e SECRET_KEY=...`.
7. `docker ps`, `docker port`, `curl`, commit-vergelijking.

### `labvm/status.sh`, `labvm/show_db.sh`, `labvm/test_persistence.sh`
- **status.sh**: 6 blokken (commit, venv-processen + `ss -lntp`, Docker images/containers/poorten/volumes, logs, curl, aantal gebruikers). Bewust **zonder** `set -e`: een statusoverzicht moet alles tonen, ook als één deel faalt.
- **show_db.sh**: leest `users.db` met de **sqlite3-module van Python** (de slim-image heeft geen `sqlite3`-programma). Voor de container: `docker exec -i flask-app-login python3 - /app/data/users.db`.
- **test_persistence.sh**: account maken → `deploy_docker.sh` → inloggen werkt nog (HTTP 200). Met `--volume`: backup → `docker rm` + `docker volume rm` → inloggen faalt (401) → backup terug met `docker cp` → inloggen werkt weer.

### `labvm/test_alles.sh` (alles testen met één script)
Draait **op ubuntu-te** (`cd ~/infracloud-ali/devnet && git pull && bash labvm/test_alles.sh`) of op de LABVM. Het script ziet zelf waar het draait: staat `10.123.0.254` in `hostname -I`, dan zit het op de server en voert het de commando's gewoon lokaal uit in plaats van via SSH (de functie `remote` wordt vervangen door `bash -c`). Op de server slaat het de externe test over: vanaf binnen kan je het externe IP van de router niet bereiken (geen *hairpin NAT*; getest: HTTP 000). Daar: 19 checks. Op de LABVM: 22 checks.
Controleert alleen, wijzigt niets. 7 blokken: (1) SSH met sleutel, (2) commit op de server = GitHub, (3) per container: `running`, `healthy`, gebruiker `appuser`, restart `unless-stopped` (met `docker inspect --format`), (4) volume bestaat, gekoppeld op `/app/data`, `users.db` aanwezig, (5) HTTP 200 op localhost en op 10.123.0.254, (6) extern via de Static PAT (200 en dezelfde versie), (7) nieuwe gebruiker: juist wachtwoord 200, fout wachtwoord 401.
Hoe het werkt: de functie `check "omschrijving" "verwacht" "gekregen"` vergelijkt en telt OK / NIET OK. Omdat de vergelijking in een `if` staat, stopt `set -e` het script niet bij een NIET OK: je ziet altijd het volledige rapport. Op het einde geeft `[ "$FOUT" -eq 0 ]` de exitcode (0 = alles OK, 1 = minstens één fout). Getest: 22 OK; met een fout extern IP: 16 OK, 6 NIET OK, exitcode 1.
Niet automatisch: de Alpine-client (je moet daar inloggen) → `wget -qO- http://10.123.0.254:5050/ | grep Versie`.

### `set -e` in één test
```bash
bash -c 'set -e; false; echo "dit zie je niet"'   # toont niets, exitcode 1
bash -c 'false; echo "dit zie je wel"'            # zonder set -e gaat het gewoon door
```

---

## 4. De Dockerfiles

| Regel | Wanneer | Betekenis |
|---|---|---|
| `FROM python:3.12-slim` | build | basis-image: kleine Debian met Python 3.12 |
| `WORKDIR /app` | build | werkmap (wordt aangemaakt); volgende commando's draaien hier |
| `COPY requirements.txt .` | build | alleen de lijst met pakketten kopiëren |
| `RUN pip install --no-cache-dir -r requirements.txt` | build | pakketten installeren **in het image**; `--no-cache-dir` = image kleiner |
| `COPY . .` | build | de rest van de code (behalve wat in `.dockerignore` staat) |
| `ENV PYTHONUNBUFFERED=1` | build (geldt bij run) | Python-output meteen tonen in `docker logs` |
| `ENV DATABASE_PATH=/app/data/users.db` | login-app | standaardpad naar de database (in het volume) |
| `RUN useradd --uid 10001 … appuser` + `chown` | build | maakt een gewone gebruiker die eigenaar is van de code (en van `/app/data`) |
| `USER appuser` | run | vanaf hier draait alles, ook `CMD`, **niet als root**: bij een hack heeft de aanvaller geen root-rechten in de container |
| `HEALTHCHECK … /health` | run | Docker vraagt elke 30 s zelf `/health` op; 3x mislukt = `unhealthy` in `docker ps` (met Python, want curl zit niet in het slim-image) |
| `EXPOSE 5050` / `5051` | documentatie | zegt op welke poort de app luistert; opent **niets** |
| `CMD ["python", "flask_app.py"]` | **run** | het commando dat start bij `docker run` |

**Build-cache:** elke regel is een laag. Wijzig ik alleen code, dan hergebruikt Docker de lagen tot en met `RUN pip install` ("CACHED") en wordt alleen `COPY . .` opnieuw gedaan. Daarom komt `requirements.txt` vóór de code.

**Bouwen vs. starten:** `docker build` voert FROM/COPY/RUN/ENV uit en maakt een **image** (sjabloon, read-only). `docker run` maakt van dat image een **container** (draaiend proces met een eigen beschrijfbare laag) en voert `CMD` uit.

**Niet-root en het volume:** een volume dat nog bestanden van root bevat, kan `appuser` niet beschrijven. Daarom doet `deploy_docker.sh` vóór `docker run` eenmalig `docker run --rm --user root -v flask_login_data:/app/data … chown -R 10001:10001 /app/data`. Na een `docker cp`-restore zet `test_persistence.sh` de eigenaar ook terug, want `docker cp` maakt het bestand eigendom van root. Bewijs: `sudo docker exec flask-app-login id` geeft `uid=10001(appuser)`.

**`EXPOSE` vs `-p`:** `EXPOSE 5050` is alleen informatie in het image. `-p 5050:5050` (HOST:CONTAINER) maakt echt een koppeling: verkeer naar poort 5050 van de server gaat naar poort 5050 in de container. Zonder `-p` is de app van buiten de server niet bereikbaar.

**`.gitignore` vs `.dockerignore`:** `.gitignore` = wat niet naar **GitHub** gaat (`git add` negeert het). `.dockerignore` = wat niet in de **build context** gaat (wordt niet naar Docker gestuurd en dus ook niet door `COPY . .` in het image gezet). Beide sluiten `*.db`, `data/`, `venv/`, `.env`, logs en PID-bestanden uit: geen geheimen, geen lokale data, geen Windows/Linux-venv in het image.

---

## 5. venv versus container

| | Python venv | Docker-container |
|---|---|---|
| Wat wordt geïsoleerd | alleen Python-pakketten | bestandssysteem, processen, netwerk, pakketten, Python-versie |
| Python-versie | die van de server | die uit het image (3.12) |
| Nodig op de server | git, python3, pip, python3-venv | git, docker.io |
| Starten | `nohup python app.py &`, PID-bestand | `docker run -d`, containernaam |
| Stoppen | `kill <PID>` | `docker stop <naam>` |
| Logs | `~/flask_run/<app>.log` | `docker logs <naam>` |
| Herstart na crash/reboot | nee (alleen via ons script) | ja: `--restart unless-stopped` |
| Data | map buiten de repo | named volume |
| Reproduceerbaar op andere server | hangt af van OS/Python van die server | zelfde image = zelfde resultaat |
| Grootte / snelheid | klein, snel | image ±150 MB, start ook in 1-2 s |

---

## 6. Reflectievragen

**1. Verschil venv en container?**
Een venv is een map met eigen Python-pakketten; de rest (besturingssysteem, Python zelf, systeembibliotheken, netwerk) deelt hij met de server. Een container isoleert veel meer: eigen bestandssysteem, eigen processen, eigen netwerkadres en zelfs een eigen Python-versie. Alleen de kernel van de server wordt gedeeld.

**2. Voordelen van Docker voor reproduceerbare deployment?**
Het image bevat alles (OS-laag, Python, pakketten, code), dus op elke server met Docker werkt het hetzelfde. Het Dockerfile beschrijft de omgeving als code in GitHub. Bouwen gaat snel dankzij de build-cache, en een oude versie terugzetten is gewoon een oud image starten. Apps zitten elkaar niet in de weg.

**3. Welke software moet op de server?**
venv: `git`, `python3`, `python3-pip`, `python3-venv` (+ `curl` om te testen). Flask zit in de venv.
Docker: `git` en `docker.io` (Docker Engine). Python en Flask zitten in het image, niet op de server.
Bij beide: SSH-server (om vanaf de LABVM te werken).

**4. Netwerkverkeer externe client → Flask in container?**
Client → `<EXT-IP>:50505` → router-1 ziet de Static PAT-regel en vervangt het doel door `10.123.0.254:5050` → server → Docker-regel van `-p 5050:5050` stuurt het door naar `172.17.0.x:5050` in de container → Flask luistert op `0.0.0.0:5050` en antwoordt. Het antwoord gaat dezelfde weg terug; de router vertaalt het bronadres terug naar `<EXT-IP>:50505`.

**5. Meerdere apps op meerdere servers?**
Docker: één keer een image bouwen en op elke server hetzelfde image starten, met één script dat via SSH alle servers afloopt (een lus over een lijst met IP's). venv is minder geschikt, want elke server moet dan dezelfde OS- en Python-versie hebben. Voor heel veel servers gebruikt men later ook een registry (Docker Hub) en tools als Ansible of Kubernetes, maar dat valt buiten deze cursus.

---

## 7. De 31 evaluatievragen

Per vraag: **(a)** commando's · **(b)** wat ik zie · **(c)** uitleg · **(d)** bijvraag + antwoord.

### Linux en serverbeheer

**1. Beide apps manueel starten op de LABVM en aantonen dat ze werken (ook login).**
(a)
```bash
cd ~/infracloud-ali/devnet/flask_app
python3 -m venv venv && source venv/bin/activate && python -m pip install -r requirements.txt
nohup python -u flask_app.py > app.log 2>&1 &
deactivate; cd ../flask_app_login
python3 -m venv venv && source venv/bin/activate && python -m pip install -r requirements.txt
nohup python -u flask_app_login.py > app.log 2>&1 &
curl -s localhost:5050 | grep Versie
bash test_script_flask_app_login.sh 127.0.0.1 5051
```
(b) `Versie 1`; login v2 juist → `HTTP 200`, fout wachtwoord → `HTTP 401`.
(c) Elke app heeft een eigen venv met de pakketten uit requirements.txt. `nohup … &` start op de achtergrond. Het testscript maakt een account en logt in met een juist en een fout wachtwoord.
(d) *Waarom een eigen venv per app?* → Elke app kan dan andere versies van pakketten hebben zonder conflict.

**2. Welk proces luistert op welke poort? Waar staan de foutmeldingen?**
(a) `ssh cisco@10.123.0.254 "ss -lntp | grep -E ':505[01]'; ps -fp \$(cat ~/flask_run/flask_app.pid)"` en `tail ~/flask_run/flask_app.log`. Docker: `sudo docker logs flask-app`.
(b) `LISTEN 0.0.0.0:5050 users:(("python",pid=1234,…))`; dezelfde PID in `ps`.
(c) `ss -lntp`: l=luisterend, n=numeriek, t=TCP, p=proces. Fouten staan in het logbestand omdat `2>&1` ook stderr daarheen stuurt. Bij Docker zitten ze in `docker logs`.
(d) *Waarom zie je bij Docker `docker-proxy` op de poort?* → Docker publiceert de poort; het echte Python-proces zit in de container.

**3. Waar staat je script, welke rechten? Uitvoeren zonder x-recht? `./script.sh` vs `bash script.sh`?**
(a) `ls -l labvm/` · `bash labvm/status.sh` · `chmod +x labvm/status.sh && ./labvm/status.sh`
(b) bv. `-rwxr-xr-x` (x = uitvoerbaar) of `-rw-r--r--`.
(c) `bash script.sh` start bash zelf en geeft het script als bestand mee: er is geen x-recht nodig. `./script.sh` laat het systeem het bestand uitvoeren: daarvoor zijn x-recht en de shebang `#!/bin/bash` nodig.
(d) *Wat doet `source config.sh`?* → Voert het uit in de **huidige** shell, zodat de variabelen beschikbaar blijven.

**4. Poort van een venv-app vrijmaken voor Docker zonder de andere te storen; daarna herstellen.**
**Alles in één script (op ubuntu-te):** `cd ~/infracloud-ali/devnet && bash server/vraag4_poort_vrijmaken.sh`. Het zet zelf de beginsituatie klaar (beide apps in venv), voert stap 1–6 uit met een pauze na elke stap (Enter = verder, `--snel` = zonder pauzes) en controleert zelf: PID-bestand = proces op 5050, poort vrij, login-app 200 met **zelfde PID**. Na de demo: `bash server/vraag4_poort_vrijmaken.sh --docker-terug`. De testcontainer heet `test-app`, zodat de echte container `flask-app` (gestopt) blijft bestaan.
(a) De commando's met de hand, op ubuntu-te (`cd ~/infracloud-ali/devnet`). Beginsituatie: beide apps in venv.
```bash
# 1. PID en proces controleren VÓÓR het stoppen (stop ik wel het juiste proces?)
cat ~/flask_run/flask_app.pid
ps -p $(cat ~/flask_run/flask_app.pid) -o pid,cmd
sudo ss -lntp | grep 5050                 # zelfde PID als in het PID-bestand?
sudo ss -lntp | grep 5051                 # noteer de PID van de login-app
# 2. ALLEEN flask_app stoppen (stopt enkel de PID uit flask_app.pid)
bash server/stop_venv.sh flask_app
# 3. Poort vrij?
sudo ss -lntp | grep 5050                 # geen uitvoer = vrij
# 4. Andere app getest: draait nog, ZELFDE PID als bij stap 1
curl -s -o /dev/null -w "%{http_code}\n" localhost:5051/login
sudo ss -lntp | grep 5051
# 5. Docker op de vrije poort
sudo docker rm -f flask-app 2>/dev/null; sudo docker run -d --name flask-app -p 5050:5050 flask-app-image
sudo ss -lntp | grep 5050                 # nu docker-proxy
curl -s localhost:5050 | grep Versie
# 6. Beginsituatie herstellen
sudo docker rm -f flask-app
bash server/start_venv.sh flask_app
sudo ss -lntp | grep -E ":505[01] "       # weer 2x python
```
(b) Getest op 16/12: `flask_app.pid` = 36648 en `ps` toont `/home/cisco/venvs/flask_app/bin/python -u flask_app.py`; ss toont `python,pid=36648` op 5050. Na `stop_venv.sh`: "poort 5050 is vrij" en `grep 5050` geeft niets. Login-app: HTTP 200 en **nog steeds PID 36655** (niet onderbroken). Container: `docker-proxy` op 5050, `Versie 1`. Na herstel: 5050 `python,pid=36951` (nieuw PID), 5051 nog altijd 36655.
(c) Elke app heeft een **eigen PID-bestand** (`~/flask_run/flask_app.pid`, `~/flask_run/flask_app_login.pid`). `stop_venv.sh flask_app` stopt alleen die ene PID, dus de login-app blijft draaien. Je controleert de PID eerst met `ps`, zodat je zeker niet een verkeerd proces stopt (een PID kan hergebruikt zijn na een reboot). Dat de login-app hetzelfde PID houdt, bewijst dat hij niet herstart is. Dat de tweede app 200 geeft, bewijst dat hij nog werkt.
(d) *Wat als je de container start terwijl de venv-app nog draait?* → `Bind for 0.0.0.0:5050 failed: port is already allocated`. *Waarom niet `pkill python`?* → Dat stopt ALLE Python-processen, ook de login-app.

**5. HTTP-aanvraag terugvinden in de log; hoe komen fouten in hetzelfde bestand?**
(a) `curl -s localhost:5050/bestaatniet` en dan `tail -3 ~/flask_run/flask_app.log` (Docker: `sudo docker logs --tail 3 flask-app`).
(b) `10.123.0.254 - - [15/Dec/2026 10:00:01] "GET /bestaatniet HTTP/1.1" 404 -`
(c) Werkzeug logt per aanvraag IP, tijd, methode+pad en statuscode. `> app.log` stuurt stdout (1) naar het bestand, `2>&1` stuurt stderr (2) naar dezelfde plaats als 1.
(d) *Wat als je `2>&1 > app.log` schrijft?* → Dan gaat stderr naar het scherm (oude stdout); de volgorde telt.

### GitHub en Python venv

**6. Welke bestanden heeft iemand nodig om je apps op een nieuwe server te installeren?**
(a) Open `https://github.com/AliAksoy1801/infracloud-ali/tree/main/devnet`.
(b) README.md, `flask_app.py`/`flask_app_login.py`, `templates/`, `static/`, `requirements.txt`, Dockerfile, scripts.
(c) De code + templates/static zijn de app, `requirements.txt` zegt welke pakketten, README zegt hoe. Geen venv, geen database, geen geheimen: die maakt de server zelf.
(d) *Waarom staat de venv niet op GitHub?* → Groot, gebonden aan OS/Python-versie; je maakt hem opnieuw met requirements.txt.

**7. `git clone` vs `git pull`; commit op server vs GitHub.**
(a) `ssh cisco@10.123.0.254 'git -C ~/infracloud-ali log --oneline -1; git -C ~/infracloud-ali rev-parse HEAD'` en `git ls-remote https://github.com/AliAksoy1801/infracloud-ali.git refs/heads/main`.
(b) Twee keer dezelfde hash.
(c) `clone` = volledige kopie maken (alleen de eerste keer, de map mag nog niet bestaan). `pull` = nieuwe commits ophalen en samenvoegen in een bestaande kopie. Het deployscript kiest automatisch op basis van `[ -d ~/infracloud-ali/.git ]`.
(d) *Wat doet `--ff-only`?* → Alleen "vooruitspoelen"; als de server lokale wijzigingen heeft, stopt het in plaats van te mergen.

**8. Venv maken; bewijzen dat je de juiste Python gebruikt.**
**Alles in één script (op ubuntu-te):** `cd ~/infracloud-ali/devnet && bash server/vraag8_venv_python.sh` (pauze na elke stap; `--snel` = zonder). Het toont `which python3` vóór de venv (`/usr/bin/python3`), maakt `~/venvs/test_venv`, activeert, en vergelijkt `which python` en `sys.executable` met `~/venvs/test_venv/bin/python` (2x OK), toont `$VIRTUAL_ENV`, `sys.prefix` vs `sys.base_prefix` (`/usr`) en `pip -V`, doet `deactivate` (weer `/usr/bin/python3`), toont hoe mijn scripts de venv-Python rechtstreeks aanroepen, en ruimt de test-venv op. De venvs van de apps worden niet aangeraakt.
(a) `python3 -m venv venv && source venv/bin/activate && which python && python -c "import sys; print(sys.executable)"`; op de server: `~/venvs/flask_app/bin/python -c "import sys,flask; print(sys.executable, flask.__version__)"`.
(b) `/home/cisco/.../venv/bin/python`, niet `/usr/bin/python3`.
(c) `activate` zet de venv-map vooraan in `$PATH`. Mijn scripts roepen direct `~/venvs/<app>/bin/python` aan: dat is hetzelfde als activeren.
(d) *Wat doet `deactivate`?* → Zet `$PATH` terug; reeds gestarte processen draaien gewoon verder.

**9. Hoe installeert je script de dependencies? ModuleNotFoundError herkennen.**
(a) `grep pip server/prep_venv.sh` → `"$VENV_DIR/$APP/bin/python" -m pip install -r requirements.txt`. Fout tonen: `/usr/bin/python3 flask_app.py`.
(b) `ModuleNotFoundError: No module named 'flask'`
(c) `python -m pip` gebruikt gegarandeerd de pip van díe Python. De fout betekent: pakket niet geïnstalleerd in de Python die je gebruikt (verkeerde venv of vergeten te installeren).
(d) *Waarom vaste versies (`Flask==3.1.3`)?* → Elke server krijgt exact dezelfde versies = reproduceerbaar.

**10. Installatie-instructies voor beide methodes; wat laat je buiten de Docker-build?**
(a) `README.md` (secties venv en Docker); `cat flask_app/.dockerignore`.
(b) `*.db data/ venv/ .venv/ __pycache__/ *.log *.pid .env .git/`
(c) `.dockerignore` houdt lokale data, venvs (verkeerd OS) en geheimen uit het image en maakt de build context klein. `.gitignore` doet hetzelfde voor GitHub; het zijn twee aparte mechanismen.
(d) *Wat als `venv/` in het image komt?* → Groter image, en een Windows/LABVM-venv werkt niet in de container.

### Scripting en automatisering

**11. Prep-script opnieuw uitvoeren.**
(a) `ssh cisco@10.123.0.254 'bash ~/infracloud-ali/devnet/server/prep_venv.sh'`
(b) "Alle pakketten zijn al aanwezig", "venv bestaat al", "Requirement already satisfied".
(c) Het script is **idempotent**: het controleert eerst en doet alleen wat nodig is. Mappen blijven (`mkdir -p`), venvs worden niet opnieuw gemaakt, pip slaat aanwezige pakketten over.
(d) *Hoe krijg je een volledig nieuwe venv?* → `rm -rf ~/venvs/flask_app` en het script opnieuw draaien.

**12. Deployment starten vanaf de LABVM; wat draait lokaal, wat op de server?**
(a) `bash labvm/deploy_docker.sh`
(b) Stappen 1/7 … 7/7 met `HTTP 200`.
(c) Lokaal: het script zelf, `config.sh`, `ssh`, `git ls-remote`. Op de server: alles binnen `remote ...` (git clone/pull, apt, docker build/run, curl localhost).
(d) *Hoe weet je dat het op de server draait?* → `hostname` in stap 1, en `remote` = `ssh cisco@10.123.0.254`.

**13. Waar stopt je script als een installatie mislukt? `set -e` tonen.**
(a) `bash -c 'set -e; false; echo "dit zie je niet"'; echo "exitcode $?"`
(b) Alleen `exitcode 1`.
(c) `set -e` stopt het script bij het eerste commando met exitcode ≠ 0. Als `pip install` faalt, mag de app niet starten: anders draait er een kapotte of oude versie terwijl het script "klaar" lijkt.
(d) *Waar staat `set -e` niet?* → In `status.sh`, bewust: dat moet alles tonen, ook als iets faalt.

**14. App op de achtergrond starten en PID bewaren; wat na `deactivate` en na het sluiten van SSH?**
(a) `cat server/start_venv.sh` (regel met `nohup … &` en `echo $! > …pid`); `cat ~/flask_run/flask_app.pid; ps -p $(cat ~/flask_run/flask_app.pid)`.
(b) Een PID en een `python -u flask_app.py`-proces.
(c) `&` = achtergrond, `$!` = PID van dat achtergrondproces, `nohup` = negeer het hangup-signaal dat komt als SSH sluit. `deactivate` verandert alleen `$PATH` van je shell; het proces gebruikt al de venv-Python en draait door. Na SSH sluiten blijft het draaien dankzij nohup.
(d) *Waarom geen `debug=True`?* → De reloader start een 2de proces; dan klopt de PID in het bestand niet.

**15. Hoe vervangt je script een bestaande container; conflicten bij 2de uitvoering?**
(a) `grep -A6 'for C in' labvm/deploy_docker.sh`; `bash labvm/deploy_docker.sh` twee keer.
(b) "Container flask-app bestaat -> stoppen en verwijderen", geen foutmelding.
(c) `docker ps -aq --filter name=^flask-app$` geeft een ID als de container bestaat (ook gestopt) → `docker stop` + `docker rm`. Dan pas `docker run --name` met dezelfde naam. Zonder die check krijg je "Conflict. The container name is already in use".
(d) *Gaat de database verloren?* → Nee, die zit in volume `flask_login_data`; bovendien maakt het script eerst een backup.

### Netwerk en NAT/PAT

**16. Server kan GitHub bereiken; welke routerinstellingen?**
(a) Server: `ping -c 3 8.8.8.8; curl -I https://github.com; ip route; cat /etc/resolv.conf`. Router: `show ip interface brief`, `show running-config | include nat`, `show ip route`.
(b) `HTTP/2 200`, `default via 10.123.0.1` (gateway = router).
(c) Nodig: server heeft een default gateway (router), router heeft een route naar buiten, `ip nat inside/outside` op de juiste interfaces, `access-list 1` + `ip nat inside source list 1 interface Ethernet0/0 overload` (PAT), en DNS op de server.
(d) *Ping 8.8.8.8 lukt maar github.com niet?* → DNS-probleem.

**17. Uitgaand verkeer genereren en vertaling bekijken.**
(a) Server: `ping -c 3 8.8.8.8`; router: `show ip nat translations` en `show ip nat statistics`.
(b) `icmp <EXT-IP>:x 10.123.0.254:x 8.8.8.8:x 8.8.8.8:x` en `--- <EXT-IP>:50505 10.123.0.254:5050 --- ---` (static).
(c) Inside local (10.123.0.254) wordt inside global (`<EXT-IP>`). Overload onderscheidt sessies op poort. De static regels staan er altijd.
(d) *Wat zijn "hits" en "misses"?* → Hits = pakket gebruikte een bestaande vertaling; misses = nieuwe vertaling gemaakt.

**18. Apps openen vanaf een externe client; waarom 50505 ≠ 5050?**
(a) `curl http://<EXT-IP>:50505 | grep Versie` en `curl -o /dev/null -w '%{http_code}' http://<EXT-IP>:50506/login`.
(b) `Versie X` en `200`.
(c) Static PAT vertaalt IP **én** poort, dus de externe poort is vrij te kiezen. In CML is 5050 extern gereserveerd, en zo verberg je ook de interne poort.
(d) *Kan je twee servers extern op dezelfde poort zetten?* → Nee, één extern IP + poort kan maar naar één intern adres.

**19. Eén externe aanvraag volgen tot in de container.**
(a) Router: `show ip nat translations | include 5050`; server: `sudo docker port flask-app`, `sudo docker inspect -f '{{.NetworkSettings.IPAddress}}' flask-app`; log: `sudo docker logs --tail 3 flask-app`.
(b) Client:poort → `<EXT-IP>:50505` → `10.123.0.254:5050` → `172.17.0.2:5050`.
(c) Zie schema §2. De router doet NAT (destination), Docker doet nog eens NAT van serverpoort naar containeradres. In de log zie je als bron het IP van de client (of de docker0-gateway 172.17.0.1).
(d) *Waarom zie je soms 172.17.0.1 in de log?* → Docker-proxy/NAT op de server vervangt het bronadres.

**20. Externe poort van één app wijzigen.**
(a) Router: `no ip nat inside source static tcp 10.123.0.254 5050 interface Ethernet0/0 50505`, `ip nat inside source static tcp 10.123.0.254 5050 interface Ethernet0/0 50600`, `clear ip nat translation *`. Test: `curl http://<EXT-IP>:50600` en `curl http://<EXT-IP>:50506/login`.
(b) 50600 werkt, 50505 niet meer, 50506 blijft werken.
(c) Alleen de Static PAT-regel op de router verandert. Server, container en app blijven ongewijzigd (die luisteren nog op 5050).
(d) *Moet je de container herstarten?* → Nee.

### Docker en containerbeheer

**21. Twee Dockerfiles vergelijken; build vs start.**
(a) `diff flask_app/Dockerfile flask_app_login/Dockerfile`
(b) Verschillen: EXPOSE 5050/5051, CMD-bestand, `ENV DATABASE_PATH`.
(c) FROM, WORKDIR, COPY, RUN, ENV lopen bij `docker build`. `CMD` loopt pas bij `docker run`.
(d) *Waarom `--no-cache-dir`?* → pip bewaart geen downloadcache in het image: kleiner image.

**22. Hoe controleert je script of Docker er is en werkt?**
(a) `grep -n 'command -v docker\|systemctl\|docker info\|hello-world' server/prep_docker.sh`; `systemctl status docker`.
(b) `active (running)`, "Hello from Docker!".
(c) `command -v docker` = bestaat het programma? `systemctl enable --now` = starten + autostart. `docker info` vraagt de daemon om info (faalt als de service niet draait); `hello-world` test pull + run.
(d) *Verschil docker-client en daemon?* → `docker` is de client; `dockerd` (service) doet het werk.

**23. Image + container tonen; tweede container uit hetzelfde image.**
(a) `sudo docker images | grep flask; sudo docker ps`; `sudo docker run -d --name flask-app-2 -p 5060:5050 flask-app-image; curl -s localhost:5060 | grep Versie`; opruimen `sudo docker rm -f flask-app-2`.
(b) Twee containers met hetzelfde IMAGE, andere NAME en PORTS.
(c) Een image is een sjabloon; je kan er onbeperkt containers van maken, zolang naam en hostpoort uniek zijn. Containerpoort blijft 5050.
(d) *Wat als je weer `-p 5050:5050` gebruikt?* → "port is already allocated".

**24. Poortkoppelingen; `EXPOSE` vs `-p`.**
(a) `sudo docker port flask-app; sudo docker port flask-app-login`
(b) `5050/tcp -> 0.0.0.0:5050` en `5051/tcp -> 0.0.0.0:5051`.
(c) `EXPOSE` = documentatie in het image. `-p HOST:CONTAINER` = echte koppeling bij het starten. Zonder `-p` geen toegang van buiten de server.
(d) *Wat betekent 0.0.0.0 in die output?* → Alle IP's van de server luisteren op die poort.

**25. Eén container stoppen en starten; config, logs, bereikbaarheid.**
(a) `sudo docker stop flask-app; curl -s -o /dev/null -w '%{http_code}\n' localhost:5051; sudo docker start flask-app; sudo docker inspect -f '{{.State.Status}} {{.HostConfig.PortBindings}} {{.HostConfig.RestartPolicy.Name}}' flask-app; sudo docker logs --tail 5 flask-app; curl -s localhost:5050 | grep Versie`
(b) Login-app geeft 200 terwijl flask-app gestopt is; na start `running`, poort 5050, `unless-stopped`.
(c) Elke container is apart; stop raakt de andere niet. `inspect` toont de volledige configuratie (JSON).
(d) *Verschil `stop` en `rm`?* → stop = pauzeren (container bestaat nog), rm = verwijderen.

### Testen en technisch inzicht

**26. Werkt via localhost maar niet extern: waar loopt het vast?**
Stap voor stap: (1) luisteradres `ss -lntp` → `0.0.0.0` en niet `127.0.0.1`; (2) poort/`docker port`; (3) vanaf de Alpine-client `wget -qO- http://10.123.0.254:5050/` (Alpine heeft geen curl) (werkt → probleem zit in router); (4) firewall `sudo ufw status`; (5) router `show ip nat translations`, `show running-config | include nat`, juiste inside/outside; (6) route/gateway `ip route`.
*Bijvraag:* *Hoe test je zonder browser?* → `curl -v`, toont verbinding en statuscode.

**27. Container niet in `docker ps`: gestopt, nooit gemaakt of gecrasht?**
(a) `sudo docker ps -a --filter name=flask-app; sudo docker inspect -f '{{.State.Status}} exit={{.State.ExitCode}} {{.State.Error}}' flask-app; sudo docker logs flask-app`
(b) Niet in `ps -a` → nooit aangemaakt. `Exited (0)` → netjes gestopt. `Exited (1)` + Traceback in logs → gecrasht.
(c) `ps` toont alleen draaiende, `ps -a` alle. Exitcode en logs vertellen waarom.
(d) *Waarom herstart hij niet vanzelf na `docker stop`?* → `unless-stopped`: een manuele stop wordt gerespecteerd.

**28. Zichtbare wijziging uitrollen via GitHub.**
(a) LABVM: `sed -i 's/Versie 1/Versie 2/' flask_app/flask_app.py && git commit -am "Versie 2" && git push`; dan `bash labvm/deploy_docker.sh`; extern: `curl -s http://<EXT-IP>:50505 | grep Versie`.
(b) `Versie 2`; commit server = commit GitHub.
(c) Bewijs: dezelfde commit-hash op server en GitHub, nieuw image (CREATED net), en de externe client toont de nieuwe tekst. Login-app werkt nog en de accounts zijn er nog.
(d) *Waarom ging de build sneller?* → Build-cache: alleen `COPY . .` opnieuw.

**29. Testresultaten intern en extern + login geldig/ongeldig.**
(a) `docs/TESTRESULTATEN.md`; live: `bash flask_app_login/test_script_flask_app_login.sh 10.123.0.254 5051` (intern) en `… <EXT-IP> 50506` (extern).
(b) Juist wachtwoord → 200, fout → 401.
(c) Web-login: geldige login stuurt door naar `/account`, ongeldige toont "Ongeldige gebruikersnaam of wachtwoord".
(d) *Waarom 401?* → HTTP-statuscode voor "niet geautoriseerd".

**30. venv vs container; welke voor tien servers?**
Docker: één image, overal hetzelfde resultaat, alleen `docker.io` + git nodig, automatische herstart, eenvoudige rollback. Met een lus in een Bash-script over 10 IP's draai ik dezelfde deployment overal. venv hangt af van de Python-versie en pakketten van elke server.
*Bijvraag:* *Wanneer toch venv?* → Snel lokaal ontwikkelen/testen, of als Docker niet mag.

### Extra: persistente data

**31. Waar staat de database; account blijft bestaan; `docker rm` vs `docker volume rm`.**
(a) venv: `ls -l ~/flask_data/login/users.db`. Docker: `sudo docker volume inspect flask_login_data` (Mountpoint `/var/lib/docker/volumes/flask_login_data/_data`). Bewijs: `bash labvm/test_persistence.sh --volume`; `bash labvm/show_db.sh`.
(b) Na `deploy_docker.sh`: login HTTP 200. Na `volume rm`: 401. Na backup terugzetten: 200.
(c) `docker rm` verwijdert alleen de container; het volume (en dus `users.db`) blijft en wordt aan de nieuwe container gekoppeld. `docker volume rm` wist de data echt. Daarom maken de scripts eerst een backup in `~/flask_backups/`.
(d) *Waarom geen wachtwoorden in klare tekst?* → Bij een datalek zou iedereen ze kunnen lezen. Een **hash** is een eenrichtingsberekening; met een **salt** (willekeurige tekst per gebruiker) krijgen gelijke wachtwoorden een andere hash en werken voorberekende tabellen niet. Bij inloggen wordt het ingegeven wachtwoord opnieuw gehasht en vergeleken.

---

## 8. Wat ik van de docent (github.com/yroosel) heb overgenomen
- `sample_app`: `microweb_app = Flask(__name__)`, `host="0.0.0.0", port=5050`, testen met `curl`/`wget -qO-`.
- `docker_deployment_automation_sample/deployment_sample.sh`: variabelen bovenaan in HOOFDLETTERS, een `log()`-functie met tijdstempel, de volgorde clone → build → run → curl-test.
- `PythonExperiments/flask_app/flask_app_login.py` + `test_script_flask_app_login.sh`: v1/v2 signup/login met curl.
- Afwijkend (op vraag van de opdracht): `WORKDIR /app`, `python:3.12-slim`, eerst `requirements.txt` kopiëren (build-cache), `sudo docker`, geen hardcoded Dockerfile in het script.

## 9. sudo zonder wachtwoord (alleen als setup_ssh.sh dat meldt)
```bash
ssh -t cisco@10.123.0.254 "echo 'cisco ALL=(ALL) NOPASSWD:ALL' | sudo tee /etc/sudoers.d/cisco-nopasswd"
```
