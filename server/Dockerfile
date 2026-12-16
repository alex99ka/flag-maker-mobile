# The Flag Maker engine (server/engine, fetched at ENGINE_REF by tools/deploy.sh) + Bambu Studio for Linux.
# Bambu's version must match the PC's (the 3MF is then identical; checked 2026-12-16 for 02.09.02.65).
FROM ubuntu:24.04
ARG BAMBU_VERSION=02.09.02.65
ARG BAMBU_FILE=BambuStudio_ubuntu24.04-v02.09.02.65-20261208142859.AppImage
ARG BAMBU_SHA256=7a94fed5e851157dd6ec18877a7657dd6d6407284c592736d3144555ed5bc04c
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      libgtk-3-0t64 libwebkit2gtk-4.1-0 libgl1 libegl1 libglu1-mesa libgstreamer1.0-0 \
      libgstreamer-plugins-base1.0-0 libsecret-1-0 libosmesa6 xvfb xauth ca-certificates curl \
      python3 python3-venv \
    && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL -o /tmp/bambu.AppImage "https://github.com/bambulab/BambuStudio/releases/download/v${BAMBU_VERSION}/${BAMBU_FILE}" \
    && echo "${BAMBU_SHA256}  /tmp/bambu.AppImage" | sha256sum -c - \
    && chmod +x /tmp/bambu.AppImage && cd /opt && /tmp/bambu.AppImage --appimage-extract >/dev/null \
    && mv squashfs-root bambu && chmod -R a+rX bambu && rm /tmp/bambu.AppImage  # the AppImage extracts root-only; the server runs as uid 1000
WORKDIR /srv
COPY requirements.txt req-server.txt
COPY engine/app/requirements.txt req-engine.txt
RUN python3 -m venv /venv && /venv/bin/pip install --no-cache-dir -r req-server.txt -r req-engine.txt
COPY engine/app engine/app
COPY app app
ENV PATH=/venv/bin:$PATH BAMBU_STUDIO=/opt/bambu/AppRun INTERVIEW_ARIAL_FONT=/data/arialbd.ttf
# uid 1000 is the server's first user (alex), so the key files it owns (mode 600) stay readable.
USER 1000:1000
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
