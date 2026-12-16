# DEMO-SPIEKBRIEF (evaluatie)

## Variant DevNet-sandbox (getest op 15/12)
Server via router: `export SERVER_IP=10.10.20.171 SSH_PORT=2222` (in elke Git Bash-terminal).
Extern IP = `10.10.20.171` → `http://10.10.20.171:50505` en `http://10.10.20.171:50506/login`.
Twee terminals open laten (internet voor de server, zie [SANDBOX.md](SANDBOX.md)):
`python sandbox/mini_proxy.py` en `ssh -p 2222 -N -R 0.0.0.0:3128:127.0.0.1:3128 cisco@10.10.20.171`.
Overal waar hieronder `ssh cisco@10.123.0.254` staat: `ssh -p 2222 cisco@10.10.20.171`.
Plakken in de CML-console geeft `^[[200~cd: command not found`? Dat zijn extra tekens van "bracketed paste".
Oplossing (eenmalig op de server): `echo "set enable-bracketed-paste off" >> ~/.inputrc`, daarna opnieuw inloggen. Of typ het commando met de hand.

**Korte commando's op ubuntu-te** (staan in `~/.bashrc`; na opnieuw inloggen of `source ~/.bashrc`). Typ ze met de hand, niets plakken:
| Typ | Doet |
|---|---|
| `vraag4` | evaluatievraag 4: poort 5050 vrijmaken voor Docker, login-app niet storen, herstellen |
| `vraag8` | evaluatievraag 8: venv maken, `which python` + `sys.executable` bewijzen |
| `testalles` | alle checks (19 op de server) |
| `naardocker` | na `vraag4`: beide apps terug in Docker |
Instellen op een nieuwe server: `echo 'alias vraag4="bash ~/infracloud-ali/devnet/server/vraag4_poort_vrijmaken.sh"' >> ~/.bashrc` (idem voor de andere).

## Vóór de evaluatie klaarzetten (±20 min)
1. CML: lab starten (router-1, switch, server, Alpine), wachten tot alles groen is.
2. Router-console: `show ip interface brief` → noteer **extern IP Ethernet0/0** = `<EXT-IP>`.
   Controle NAT: `show running-config | include nat` (3 regels `ip nat inside source`).
3. LABVM, terminal 1:
   ```bash
   cd ~/infracloud-ali/devnet && git pull
   ssh cisco@10.123.0.254 hostname        # moet ZONDER wachtwoord lukken
   bash labvm/deploy_docker.sh            # images gebouwd + containers draaien
   bash labvm/status.sh                   # alles groen? HTTP 200 x2
   bash labvm/test_alles.sh               # 22 OK, 0 NIET OK?
   # of OP ubuntu-te: cd ~/infracloud-ali/devnet && git pull && bash labvm/test_alles.sh   # 19 OK
   ```
4. Testaccount: `curl -X POST -F username=demo -F password=Demo1234! http://10.123.0.254:5051/signup/v2`
5. Browser op LABVM/laptop: `http://<EXT-IP>:50505` en `http://<EXT-IP>:50506/login` → bladwijzers.
6. Zorg dat `flask_app.py` op **Versie 1** staat (voor de update-demo).
7. Terminals open laten: **T1** LABVM (devnet-map) · **T2** `ssh cisco@10.123.0.254` · **T3** router-console · **T4** Alpine-console.
8. `docs/UITLEG.md` open in een venster.

## Volgorde van de demo (±10 min)
| # | Wat | Commando | Terminal |
|---|---|---|---|
| 1 | Overzicht | `bash labvm/status.sh` | T1 |
| 2 | Code in GitHub | browser: github.com/AliAksoy1801/infracloud-ali/tree/main/devnet | – |
| 3 | Intern testen | `wget -qO- http://10.123.0.254:5050/ \| grep Versie` (Alpine heeft geen curl, wel wget) | T4 (Alpine) |
| 4 | Extern testen | browser `http://<EXT-IP>:50505` + login op `:50506/login` | browser |
| 5 | Login geldig/ongeldig | `bash flask_app_login/test_script_flask_app_login.sh 10.123.0.254 5051` | T1 |
| 6 | NAT | `show ip nat translations` + `show ip nat statistics` | T3 |
| 7 | Update | `sed -i 's/Versie 1/Versie 2/' flask_app/flask_app.py && git commit -am "Versie 2" && git push && bash labvm/deploy_docker.sh` | T1 |
| 8 | Bewijs update | browser refresh `:50505` → **Versie 2**; commit server = GitHub in de output | browser/T1 |
| 9 | Persistentie | `bash labvm/test_persistence.sh` + `bash labvm/show_db.sh` | T1 |
| 10 | Tweede run zonder fouten | `bash labvm/deploy_docker.sh` nog eens | T1 |
| 11 | set -e | `bash -c 'set -e; false; echo "dit zie je niet"'` | T1 |
| 12 | venv-versie | `bash labvm/deploy_venv.sh` (stopt containers, start venv) → terug: `bash labvm/deploy_docker.sh` | T1 |

## Snelle commando's op de server (T2)
```bash
sudo docker ps -a                         sudo docker logs --tail 10 flask-app
sudo docker port flask-app                sudo docker volume inspect flask_login_data
sudo docker inspect -f '{{.State.Status}} {{.State.ExitCode}}' flask-app
ss -lntp | grep 505                       cat ~/flask_run/flask_app.pid
tail ~/flask_run/flask_app.log            git -C ~/infracloud-ali log --oneline -3
```

## Als er iets misgaat
| Symptoom | Eerste commando | Oplossing |
|---|---|---|
| Container weg uit `docker ps` | `sudo docker ps -a`, `docker logs` | `sudo docker start flask-app` of `deploy_docker.sh` |
| "port is already allocated" | `ss -lntp \| grep 5050` | venv-app stoppen: `bash server/stop_venv.sh flask_app` |
| Extern niet bereikbaar, intern wel | router `show ip nat translations` | NAT-regels / inside-outside controleren |
| Server geen internet | `ping 8.8.8.8`, `ip route` | gateway / `overload`-regel op router |
| SSH vraagt wachtwoord | – | `bash labvm/setup_ssh.sh` |
| Versie 2 niet zichtbaar | commit server vs GitHub in `status.sh` | `git push` vergeten? opnieuw deployen |
| Na de demo terug naar Versie 1 | `sed -i 's/Versie 2/Versie 1/' flask_app/flask_app.py && git commit -am "Terug naar Versie 1" && git push` | |
