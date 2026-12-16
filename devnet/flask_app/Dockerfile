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

# Veiligheid: de app draait NIET als root. We maken een gewone gebruiker "appuser"
# met een vast nummer (UID 10001), die eigenaar wordt van de code.
# Wordt de app ooit gehackt, dan heeft de aanvaller geen root-rechten in de container.
RUN useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin appuser \
    && chown -R appuser:appuser /app
# Vanaf hier draait alles (ook CMD) als appuser
USER appuser

# HEALTHCHECK: Docker vraagt elke 30 s zelf /health op in de container.
# Lukt dat 3 keer na elkaar niet, dan wordt de status "unhealthy" (zichtbaar in "docker ps").
# We gebruiken Python, want curl zit niet in het slim-image.
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5050/health', timeout=2)" || exit 1

# Documentatie: de app luistert in de container op poort 5050
# (de poort wordt pas echt bereikbaar met "docker run -p 5050:5050")
EXPOSE 5050

# Commando dat start wanneer de container start
CMD ["python", "flask_app.py"]
