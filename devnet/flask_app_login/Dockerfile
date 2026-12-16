# Dockerfile voor flask_app_login (registreren, inloggen, SQLite-database)
# Bouwen (op de CML-server):  sudo docker build -t flask-app-login-image .
# Starten:  sudo docker run -d --name flask-app-login -p 5051:5051 \
#             -v flask_login_data:/app/data -e DATABASE_PATH=/app/data/users.db \
#             -e SECRET_KEY=... flask-app-login-image

# Basis-image: Debian "slim" met Python 3.12 al geïnstalleerd
FROM python:3.12-slim

# Werkmap in de container
WORKDIR /app

# Eerst requirements installeren (aparte laag = build-cache, zie flask_app/Dockerfile)
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Daarna de code kopiëren
COPY . .

# Logs meteen tonen in "docker logs"
ENV PYTHONUNBUFFERED=1

# Standaardpad van de database. In /app/data koppelen we een Docker-volume,
# zodat de gebruikers blijven bestaan als de container verwijderd wordt.
ENV DATABASE_PATH=/app/data/users.db

# Veiligheid: de app draait NIET als root. We maken een gewone gebruiker "appuser"
# met een vast nummer (UID 10001), die eigenaar wordt van de code en de map /app/data (database).
# Wordt de app ooit gehackt, dan heeft de aanvaller geen root-rechten in de container.
RUN useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin appuser \
    && mkdir -p /app/data && chown -R appuser:appuser /app/data
# Vanaf hier draait alles (ook CMD) als appuser
USER appuser

# HEALTHCHECK: Docker vraagt elke 30 s zelf /health op in de container.
# Lukt dat 3 keer na elkaar niet, dan wordt de status "unhealthy" (zichtbaar in "docker ps").
# We gebruiken Python, want curl zit niet in het slim-image.
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5051/health', timeout=2)" || exit 1

# Documentatie: de app luistert op poort 5051 in de container
EXPOSE 5051

# Startcommando
CMD ["python", "flask_app_login.py"]
