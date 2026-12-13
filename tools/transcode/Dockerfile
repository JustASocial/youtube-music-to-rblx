# Free Render web service for tools/transcode/server.mjs.
# Roblox `Sound` only decodes MP3/OGG/WAV, so this container owns ffmpeg and
# converts the YouTube audio stream to a 128 kbps MP3 on first request.
FROM node:20-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends ffmpeg ca-certificates curl python3-minimal \
    && curl -fsSL https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_linux -o /usr/local/bin/yt-dlp \
    && chmod a+rx /usr/local/bin/yt-dlp \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY server.mjs ./

ENV NODE_ENV=production \
    PORT=10000 \
    HOST=0.0.0.0 \
    CACHE_DIR=/tmp/cache \
    CACHE_MAX_MB=512 \
    OUT_BR=128

EXPOSE 10000

# Render terminates TLS itself; the container only speaks plain HTTP.
CMD ["node", "server.mjs"]
