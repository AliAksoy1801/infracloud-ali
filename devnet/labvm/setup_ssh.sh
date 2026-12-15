#!/bin/bash
# =====================================================================
# setup_ssh.sh - Eenmalig: inloggen op de server ZONDER wachtwoord (SSH-sleutel)
# Wat:   1) maakt een SSH-sleutelpaar op de LABVM (als het nog niet bestaat)
#        2) zet de publieke sleutel op de server (ssh-copy-id)
#           -> hier typ je ÉÉN keer het wachtwoord van de server
#        3) test: inloggen zonder wachtwoord + sudo zonder wachtwoord
# Waar:  op de LABVM
# Start: bash labvm/setup_ssh.sh
# Waarom: de deployscripts moeten zonder manuele tussenstappen kunnen draaien.
# =====================================================================
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/config.sh"

# 1. Sleutelpaar: privé-sleutel (blijft op LABVM) + publieke sleutel (.pub, mag naar de server)
if [ ! -f "$HOME/.ssh/id_ed25519" ]; then
    ssh-keygen -t ed25519 -N "" -f "$HOME/.ssh/id_ed25519"
else
    echo "Sleutel bestaat al: $HOME/.ssh/id_ed25519"
fi

# 2. Publieke sleutel in ~/.ssh/authorized_keys op de server zetten (vraagt 1x het wachtwoord)
if ssh $SSH_OPTS "$SERVER" true 2>/dev/null; then
    echo "Inloggen zonder wachtwoord werkt al"
else
    ssh-copy-id -p "$SSH_PORT" -o StrictHostKeyChecking=accept-new "$SERVER"
fi

# 3. Testen
remote 'echo "OK: ingelogd op $(hostname) zonder wachtwoord"'
if remote 'sudo -n true' 2>/dev/null; then
    echo "OK: sudo werkt zonder wachtwoord"
else
    echo "LET OP: sudo vraagt een wachtwoord. Voer dit één keer uit (typ het wachtwoord):"
    echo "  ssh -t -p $SSH_PORT $SERVER \"echo '$SERVER_USER ALL=(ALL) NOPASSWD:ALL' | sudo tee /etc/sudoers.d/$SERVER_USER-nopasswd\""
fi
