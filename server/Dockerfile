# Serveur de synchronisation WHITE-TEK DiVisit (facultatif).
# À placer derrière un reverse-proxy HTTPS (voir deploy/) ou un VPN ; jamais exposé directement.
FROM python:3.13-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 DIVISIT_DATA=/data
RUN useradd --system --uid 10001 divisit && mkdir /data && chown divisit /data
WORKDIR /srv
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY divisit_server ./divisit_server
USER divisit
VOLUME ["/data"]
EXPOSE 47820
HEALTHCHECK CMD python -c "import urllib.request;urllib.request.urlopen('http://127.0.0.1:47820/api/v1/hello',timeout=3)"
CMD ["python", "-m", "divisit_server", "serve", "--host", "0.0.0.0", "--port", "47820"]
