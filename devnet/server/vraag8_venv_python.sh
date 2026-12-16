#!/bin/bash
# =====================================================================
# vraag8_venv_python.sh - Evaluatievraag 8 in één script:
#   een venv aanmaken en BEWIJZEN dat je de juiste Python-interpreter gebruikt
#   (uitvoer van "which python" en sys.executable vergelijken met het pad van de venv).
# Waar:    op de server ubuntu-te
# Starten: cd ~/infracloud-ali/devnet && bash server/vraag8_venv_python.sh
#          bash server/vraag8_venv_python.sh --snel   (zonder pauzes)
# Stappen: 1) welke Python VOOR de venv?   2) venv aanmaken
#          3) activeren + vergelijken       4) deactivate: terug naar systeem-Python
#          5) zonder activeren (zo doen mijn deploy-scripts het)   6) opruimen
# =====================================================================
set -e
VENV="$HOME/venvs/test_venv"

pauze() {
    if [ "$1" != "--snel" ] && [ -t 0 ]; then
        read -r -p "   ... druk Enter voor de volgende stap " _
    fi
}
stap() {
    echo
    echo "=================================================================="
    echo "$1"
    echo "=================================================================="
}
# vergelijk "omschrijving" "verwacht" "gekregen": toont OK of NIET OK
vergelijk() {
    if [ "$2" = "$3" ]; then
        echo "OK: $1 = $3"
    else
        echo "NIET OK: $1 -> verwacht $2, gekregen $3"
    fi
}

stap "1. Welke Python gebruik ik VOOR de venv?"
echo "\$ which python3"
which python3
echo "\$ python3 --version"
python3 --version
echo "-> dit is de systeem-Python van Ubuntu"
pauze "$1"

stap "2. Venv aanmaken: python3 -m venv $VENV"
rm -rf "$VENV"                       # oude test-venv weg, zodat het script opnieuw kan draaien
echo "\$ python3 -m venv $VENV"
python3 -m venv "$VENV"
echo "\$ ls $VENV/bin"
ls "$VENV/bin"
echo "\$ ls -l $VENV/bin/python"
ls -l "$VENV/bin/python"
echo "-> de venv heeft een eigen bin/python (een link naar de systeem-Python) en een eigen pakketmap"
pauze "$1"

stap "3. Activeren en bewijzen: which python en sys.executable = pad van de venv"
echo "\$ source $VENV/bin/activate"
# shellcheck disable=SC1091
source "$VENV/bin/activate"
echo "\$ which python"
WHICH=$(which python)
echo "$WHICH"
echo "\$ python -c \"import sys; print(sys.executable)\""
EXE=$(python -c "import sys; print(sys.executable)")
echo "$EXE"
echo "\$ echo \$VIRTUAL_ENV"
echo "$VIRTUAL_ENV"
echo "\$ python -c \"import sys; print(sys.prefix, sys.base_prefix)\""
python -c "import sys; print(sys.prefix, sys.base_prefix)"
echo "\$ pip -V"
pip -V
echo
vergelijk "which python" "$VENV/bin/python" "$WHICH"
vergelijk "sys.executable" "$VENV/bin/python" "$EXE"
echo "-> pip install zet pakketten nu in de venv, niet in het systeem"
pauze "$1"

stap "4. deactivate: terug naar de systeem-Python"
echo "\$ deactivate"
deactivate
echo "\$ which python3"
which python3
pauze "$1"

stap "5. Zonder activeren: zo starten mijn deploy-scripts de apps (start_venv.sh)"
if [ -x "$HOME/venvs/flask_app/bin/python" ]; then
    echo "\$ ~/venvs/flask_app/bin/python -c \"import sys; print(sys.executable)\""
    "$HOME/venvs/flask_app/bin/python" -c "import sys; print(sys.executable)"
    echo "-> het volledige pad naar de venv-Python gebruiken = hetzelfde als activeren, werkt ook met nohup"
else
    echo "(~/venvs/flask_app bestaat nog niet: eerst deploy_venv.sh of prep_venv.sh uitvoeren)"
fi
pauze "$1"

stap "6. Opruimen: test-venv verwijderen"
echo "\$ rm -rf $VENV"
rm -rf "$VENV"
echo "Klaar. De venvs van de apps (~/venvs/flask_app, ~/venvs/flask_app_login) zijn niet aangeraakt."
