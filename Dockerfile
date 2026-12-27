# hAI.BeetSchwestern – Godot-Web-Export + nginx
# Stage 1: Projekt headless als HTML5 exportieren
FROM debian:bookworm-slim AS export
ARG GODOT_VERSION=4.5.2
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates wget unzip fontconfig libfontconfig1 \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /opt/godot
RUN wget -q https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip \
    && wget -q https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_export_templates.tpz \
    && unzip -q Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip \
    && mv Godot_v${GODOT_VERSION}-stable_linux.x86_64 /usr/local/bin/godot \
    && mkdir -p /root/.local/share/godot/export_templates/${GODOT_VERSION}.stable \
    && unzip -q Godot_v${GODOT_VERSION}-stable_export_templates.tpz \
    && mv templates/* /root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/ \
    && rm -rf /opt/godot/*
COPY game/ /src/game/
WORKDIR /src/game
RUN mkdir -p /build \
    && godot --headless --import || true
RUN godot --headless --export-release "Web" /build/index.html \
    && test -f /build/index.html

# Stage 2: Auslieferung
FROM nginx:alpine
COPY deploy/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=export /build/ /usr/share/nginx/html/
EXPOSE 80
HEALTHCHECK --interval=30s --timeout=3s CMD wget -qO- http://127.0.0.1/ >/dev/null || exit 1
