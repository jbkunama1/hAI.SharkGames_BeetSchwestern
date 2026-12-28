# 🌱 hAI.BeetSchwestern

![Status](https://img.shields.io/badge/Status-in%20Planung-orange)
![Godot](https://img.shields.io/badge/Godot-4.5-478CBF?logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/GDScript-355570?logo=godotengine&logoColor=white)
![nginx](https://img.shields.io/badge/nginx-009639?logo=nginx&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?logo=docker&logoColor=white)
![Teil von](https://img.shields.io/badge/hAI-SharkGames-blue)

Eine moderne, entspannte **Garten-Aufbau- und Gestaltungssimulation** im Browser – „Die Sims“ trifft Stardew Valley, mit echtem Gartenwissen und großer Gestaltungsfreiheit.

## 🌻 Spielidee

Aus einem verwilderten Grundstück wird Saison für Saison dein individueller Traumgarten: Nutzgarten, Lounge-Paradies, Naturgarten – oder alles zusammen.

- 🏡 **Gartenausbau** mit einer Bibliothek von über 250 Objekten (Wege, Terrassen, Teiche, Gartenhäuser, Möbel, Beleuchtung, Deko …)
- 🥕 **Gärtnern** mit über 60 Pflanzen, Mischkultur, Fruchtfolge und Jahreszeiten
- 🌦️ **Simulation** von Wetter, Boden, Sonne/Schatten, Schädlingen und Nützlingen
- 📸 **Fotomodus**, Spaziermodus, Besucher und Garten-Galerie
- 🎯 Kampagne, Sandbox und Herausforderungen

## 👭 Die BeetSchwestern

| Figur | Rolle |
|---|---|
| 🌿 **Flora** | Pflanzen-Expertin: Aussaat, Pflege, Mischkultur, Anbau-Aufträge |
| 🌹 **Rosa** | Gestalterin: Stile, Wege, Beleuchtung, Gestaltungs-Aufträge |

## 📁 Projektstruktur

```text
.
├── PROMPT.md               Hauptprompt für die KI-Umsetzung
├── PROMPT_WIRTSCHAFT.md    Optionaler Erweiterungsprompt Wirtschaftssystem
├── PROMPT_SOUND.md         Optionaler Erweiterungsprompt Sound & Töne
├── PROMPT_NACHBARSCHAFT.md Optionaler Erweiterungsprompt Nachbarschaft, Café & Events
├── PROMPT_GRAFIK.md        Optionaler Erweiterungsprompt Gartengrafik-Upgrade
├── PROMPT_MULTIPLAYER.md   Optionaler Erweiterungsprompt Mehrspieler (Stufe 1)
├── README.md
├── Dockerfile              Godot-Web-Export (headless) + nginx
├── docker-compose.yml      Portainer-Stack hai-beetschwestern
├── .env.example            Umgebungsvariablen für Portainer
├── deploy/nginx.conf       Webserver-Konfiguration
├── .github/workflows/      GHCR-Build bei Push auf main
└── game/                   Godot-4.5-Projekt
    ├── project.godot       (kommt mit dem Spielcode)
    ├── export_presets.cfg  Export-Preset „Web“
    ├── scenes/             Szenen (.tscn)
    ├── scripts/            GDScript (Simulation, Wirtschaft, Nachbarn, Audio …)
    ├── assets/             Modelle, Texturen, Sounds, Schriften
    └── data/               JSON: Pflanzen, Objekte, Stile, Aufträge, Dialoge
```

Spiellogik und Darstellung bleiben getrennt. Neue Pflanzen und Objekte werden ohne Codeänderung über `game/data/` ergänzt.

## 🛠️ Tech-Stack

| Bereich | Technik |
|---|---|
| Engine | Godot 4.5, GDScript, Renderer „GL Compatibility“ |
| Daten | JSON-Dateien (datengetrieben), Spielstände in `user://` |
| Auslieferung | HTML5-Web-Export über nginx:alpine |
| Betrieb | Docker, GHCR, Portainer |

## 🚀 Deployment

1. 🧩 Godot-Projekt nach `game/` legen (`game/project.godot` muss existieren)
2. ⚙️ Push auf `main` → GitHub Actions exportiert das Spiel headless mit Godot 4.5.2 und pusht `ghcr.io/jbkunama1/hai-beetschwestern:latest`
   (ohne `game/project.godot` wird der Build übersprungen)
3. 📦 In Portainer einen Stack `hai-beetschwestern` aus `docker-compose.yml` anlegen, ohne Traefik
4. 🔌 Umgebungsvariablen aus `.env.example` setzen: `PORT` (Standard `8090`), `IMAGE_TAG`, `TZ`
5. 🌐 Aufruf: `http://<server>:8090`

- 💾 Kein Volume nötig: Spielstände liegen im Browser (IndexedDB)
- 🔐 Keine Geheimnisse im Repository
- 🔁 Godot-Version anpassen: `docker build --build-arg GODOT_VERSION=4.5.2 .`

## 📝 Entwicklung

Die Entwicklung erfolgt über KI-Prompts:

| Datei | Inhalt |
|---|---|
| 📜 [`PROMPT.md`](PROMPT.md) | Hauptprompt für das komplette Spiel |
| 💰 [`PROMPT_WIRTSCHAFT.md`](PROMPT_WIRTSCHAFT.md) | Optionale Erweiterung: Wochenmarkt, Verarbeitung, Gartenbesuche, Kosten, Finanzübersicht (Abschnitte einzeln umsetzbar) |
| 🔊 [`PROMPT_SOUND.md`](PROMPT_SOUND.md) | Optionale Erweiterung: UI-Töne, Garten- und Umgebungsgeräusche, Musik, Stimm-Laute von Flora & Rosa (prozedural, ohne Audiodateien lauffähig) |
| 🏘️ [`PROMPT_NACHBARSCHAFT.md`](PROMPT_NACHBARSCHAFT.md) | Optionale Erweiterung in einer Ausbaustufe: 5 Nachbarn mit Herzen & Pinnwand, Gartencafé, 4 Jahreszeiten-Events (setzt Wirtschaft voraus) |
| 🎨 [`PROMPT_GRAFIK.md`](PROMPT_GRAFIK.md) | Optionale Erweiterung: Gartengrafik-Upgrade nur für die 3D-Gartenszene (CC0-Modelle, Shader-Gras, Licht, Wasser, Post-Processing, Grafikstufen) – Menüs und UI bleiben unverändert |
| 🌐 [`PROMPT_MULTIPLAYER.md`](PROMPT_MULTIPLAYER.md) | Optionale Erweiterung für Pillowfort: Mehrspieler Stufe 1 (asynchron) – Gärten besuchen, Herzen, Geschenke, Gartencodes, Bestenliste; dazu dauerhaftes Speichern auch außerhalb von Pillowfort |
