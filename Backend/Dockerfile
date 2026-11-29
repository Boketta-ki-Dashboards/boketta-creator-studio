# Creator Studio Media Service – container image for Mac-independent cloud hosting
# (Koyeb, Render, Google Cloud Run …). Build context: the Backend directory.
#   docker build -t creatorstudio-media Backend
#   docker run -e MEDIA_SERVICE_TOKEN=<40+ chars> -p 8080:8080 creatorstudio-media
FROM python:3.12-slim

# Deno is the JavaScript runtime yt-dlp uses for YouTube (official static binary image).
COPY --from=denoland/deno:bin-2.2.0 /deno /usr/local/bin/deno

RUN apt-get update \
    && apt-get install -y --no-install-recommends ffmpeg ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid 10001 media

WORKDIR /app
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt
COPY media_service ./media_service

ENV MEDIA_SERVICE_MODE=cloud \
    MEDIA_SERVICE_WORK_DIR=/tmp/creatorstudio-media \
    PYTHONUNBUFFERED=1 \
    PORT=8080

USER media
EXPOSE 8080
CMD ["python", "-m", "media_service"]
