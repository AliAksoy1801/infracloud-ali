# Deployen op de Cisco DevNet CML-sandbox (10.10.20.161)

Deze pagina beschrijft hoe het project op de DevNet-sandbox draait. In het schoollab
(router met internet) heb je de stappen 3 en 4 **niet** nodig.

## Topologie (lab "Flask Deploy Ali (venv + Docker)")

```
mijn pc (VPN 192.168.254.11)
   |  AnyConnect-VPN naar de sandbox
10.10.20.0/24  (sandbox-netwerk, CML-controller 10.10.20.161, gateway 10.10.20.254)
   |
router-1 Ethernet0/0 = 10.10.20.171  (ip nat outside)
   |   Static PAT:  :2222 -> 10.123.0.254:22   (SSH)
   |                :50505 -> 10.123.0.254:5050 (flask_app)
   |                :50506 -> 10.123.0.254:5051 (flask_app_login)
router-1 Ethernet0/1 = 10.123.0.1   (ip nat inside)
   |
SW2 -- ubuntu-te 10.123.0.254 (de server)   -- client-1 (Alpine) 10.123.0.253
```

## 1. Labbestand
`flask_deploy_lab.yaml` is het labbestand van de les met drie aanpassingen:
- mijn publieke SSH-sleutel in de cloud-init van ubuntu-te (`ssh_authorized_keys`) → inloggen zonder wachtwoord
- `sudo: ALL=(ALL) NOPASSWD:ALL` voor gebruiker cisco → scripts kunnen `sudo` gebruiken zonder te vragen
- extra Static PAT op router-1: `ip nat inside source static tcp 10.123.0.254 5051 interface Ethernet0/0 50506`

## 2. Router-1: vast extern adres
Op de sandbox-bridge is er **geen DHCP**: Ethernet0/0 bleef `unassigned`. Opgelost in de console:
```
configure terminal
interface Ethernet0/0
 ip address 10.10.20.171 255.255.255.0
 no shutdown
 exit
no ip route 0.0.0.0 0.0.0.0 dhcp
ip route 0.0.0.0 0.0.0.0 10.10.20.254
end
```
Controle: `ping 10.10.20.161` → `!!!!`.

## 3. Geen internet in de sandbox → proxy via SSH-tunnel
Lab-nodes in de sandbox kunnen niet naar internet (ping 8.8.8.8 en DNS falen). Daarom kon
cloud-init Docker niet installeren. Oplossing: mijn pc heeft wel internet en geeft het door.

```
server (apt/git/pip/docker) -> 127.0.0.1:3128 -> SSH-tunnel (-R) -> mijn pc :3128 (mini_proxy.py) -> internet
container (docker build/run) -> 172.17.0.1:3128 -> (zelfde tunnel)
```
Op de pc (twee terminals open laten):
```bash
python sandbox/mini_proxy.py
ssh -p 2222 -N -R 0.0.0.0:3128:127.0.0.1:3128 cisco@10.10.20.171
```
Eenmalig op de server (sshd `GatewayPorts clientspecified` zodat containers de tunnel via 172.17.0.1 bereiken):
```bash
ssh -p 2222 cisco@10.10.20.171 'echo "GatewayPorts clientspecified" | sudo tee /etc/ssh/sshd_config.d/90-sandbox-proxy.conf && sudo systemctl restart ssh'
ssh -p 2222 cisco@10.10.20.171 'bash -s' < sandbox/use_proxy_on_server.sh
```
Ook nodig: de half-geïnstalleerde Docker-bron van cloud-init weghalen
(`sudo rm /etc/apt/sources.list.d/docker.list`), anders faalt `apt-get update` (en stopt `set -e` het script).

## 4. Scripts starten (vanaf de pc in Git Bash, of vanaf de LABVM)
```bash
export SERVER_IP=10.10.20.171 SSH_PORT=2222
bash labvm/deploy_venv.sh
bash labvm/deploy_docker.sh
bash labvm/status.sh
```
Externe test (de pc is hier de "externe client"):
```bash
curl http://10.10.20.171:50505      # flask_app
curl http://10.10.20.171:50506/login
```
