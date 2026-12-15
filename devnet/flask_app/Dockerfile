# Dockerfile voor flask_app (de "microweb app" met datum/tijd, kaart en weer)
# Bouwen (op de CML-server):  sudo docker build -t flask-app-image .     (let op het puntje)
# Starten:                    sudo docker run -d --name flask-app -p 5050:5050 flask-app-image

# Basis-image: Debian "slim" met Python 3.12 al geïnstalleerd
FROM python:3.12-slim

# Werkmap in de container; alle volgende commando's draaien hier
WORKDIR /app

# Eerst ALLEEN requirements.txt kopiëren en installeren.
# Docker bewaart elke stap als laag (build-cache): zolang requirements.txt niet wijzigt,
# hergebruikt Docker deze laag en moet pip niet opnieuw alles downloaden.
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Daarna de rest van de code (app, templates, static). Wijzigt de code, dan wordt
# alleen vanaf hier opnieuw gebouwd.
COPY . .

# Python-output niet bufferen: logs verschijnen meteen in "docker logs"
ENV PYTHONUNBUFFERED=1

# Documentatie: de app luistert in de container op poort 5050
# (de poort wordt pas echt bereikbaar met "docker run -p 5050:5050")
EXPOSE 5050

# Commando dat start wanneer de container start
CMD ["python", "flask_app.py"]
