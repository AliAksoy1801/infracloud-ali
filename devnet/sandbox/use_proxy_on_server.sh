#!/bin/bash
# =====================================================================
# use_proxy_on_server.sh - ALLEEN voor de DevNet-sandbox (geen internet op lab-nodes)
# Wat:   stelt apt, git, pip, curl en Docker in om de proxy te gebruiken die via
#        de SSH-tunnel (ssh -R 3128) op de server bereikbaar is.
#        In het schoollab (router met internet) heb je dit NIET nodig.
# Waar:  op de CML-server
# Start: ssh -p 2222 cisco@<router-IP> 'bash -s' < sandbox/use_proxy_on_server.sh
# Ongedaan maken: bash -s < sandbox/use_proxy_on_server.sh --uit
# =====================================================================
set -e
P="http://127.0.0.1:3128"          # tunnel-einde op de server zelf
PD="http://172.17.0.1:3128"        # zelfde tunnel, gezien vanuit een Docker-container (docker0)
NOP="localhost,127.0.0.1,10.123.0.0/24,10.10.20.0/24,172.17.0.0/16"

if [ "$1" = "--uit" ]; then
    sudo rm -f /etc/apt/apt.conf.d/95sandbox-proxy /etc/pip.conf /etc/systemd/system/docker.service.d/http-proxy.conf
    sudo sed -i '/_proxy=\|_PROXY=/d' /etc/environment
    sudo git config --system --unset http.proxy || true
    sudo rm -f /root/.docker/config.json "$HOME/.docker/config.json"
    echo "proxy-instellingen verwijderd"; exit 0
fi

# apt
printf 'Acquire::http::Proxy "%s";\nAcquire::https::Proxy "%s";\nAcquire::http::Pipeline-Depth "0";\n' "$P" "$P" | sudo tee /etc/apt/apt.conf.d/95sandbox-proxy >/dev/null
# omgevingsvariabelen voor alle (ook SSH-)sessies: curl, pip, python requests
sudo sed -i '/_proxy=\|_PROXY=/d' /etc/environment
printf 'http_proxy=%s\nhttps_proxy=%s\nHTTP_PROXY=%s\nHTTPS_PROXY=%s\nno_proxy=%s\nNO_PROXY=%s\n' "$P" "$P" "$P" "$P" "$NOP" "$NOP" | sudo tee -a /etc/environment >/dev/null
# git en pip
sudo git config --system http.proxy "$P"
printf '[global]\nproxy = %s\n' "$P" | sudo tee /etc/pip.conf >/dev/null
# Docker-daemon (docker pull) en containers (docker build/run)
sudo mkdir -p /etc/systemd/system/docker.service.d
printf '[Service]\nEnvironment="HTTP_PROXY=%s" "HTTPS_PROXY=%s" "NO_PROXY=%s"\n' "$P" "$P" "$NOP" | sudo tee /etc/systemd/system/docker.service.d/http-proxy.conf >/dev/null
DCFG="{\"proxies\":{\"default\":{\"httpProxy\":\"$PD\",\"httpsProxy\":\"$PD\",\"noProxy\":\"$NOP\"}}}"
sudo mkdir -p /root/.docker && echo "$DCFG" | sudo tee /root/.docker/config.json >/dev/null
mkdir -p "$HOME/.docker" && echo "$DCFG" > "$HOME/.docker/config.json"
if systemctl list-unit-files docker.service >/dev/null 2>&1; then sudo systemctl daemon-reload; sudo systemctl restart docker 2>/dev/null || true; fi
echo "proxy ingesteld ($P)"
