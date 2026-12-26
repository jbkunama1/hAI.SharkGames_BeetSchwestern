# 🌱 hAI.BeetSchwestern

![Status](https://img.shields.io/badge/Status-in%20Planung-orange)
![TypeScript](https://img.shields.io/badge/TypeScript-3178C6?logo=typescript&logoColor=white)
![Three.js](https://img.shields.io/badge/Three.js-000000?logo=threedotjs&logoColor=white)
![Vite](https://img.shields.io/badge/Vite-646CFF?logo=vite&logoColor=white)
![Node.js](https://img.shields.io/badge/Node.js-339933?logo=nodedotjs&logoColor=white)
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
├── PROMPT_NACHBARSCHAFT.md  Optionaler Erweiterungsprompt Nachbarschaft, Café & Events
├── PROMPT_SCHULMODUS.md    Optionaler Erweiterungsprompt Schulmodus
├── PROMPT_GRAFIK.md        Optionaler Erweiterungsprompt Gartengrafik-Upgrade
├── README.md
└── game/
    ├── client/             Frontend (TypeScript, Vite, Three.js)
    │   ├── src/
    │   │   ├── core/       Simulation: Zeit, Wetter, Boden, Wachstum
    │   │   ├── render/     Three.js-Szene, Kamera, Modelle
    │   │   ├── ui/         Glassmorphism-Oberfläche, Menüs
    │   │   └── companions/ Flora & Rosa: Tutorial, Tipps, Dialoge
    │   └── public/assets/  Modelle, Texturen, Sounds
    ├── server/             Node.js/Express + SQLite (Spielstände, Galerie, Highscores)
    └── data/               JSON: Pflanzen, Objekte, Stile, Aufträge, Dialoge
```

Spiellogik (`core/`) und Darstellung (`render/`, `ui/`) bleiben strikt getrennt. Neue Pflanzen und Objekte werden ohne Codeänderung über `game/data/` ergänzt.

## 🛠️ Tech-Stack

| Bereich | Technik |
|---|---|
| Frontend | TypeScript, Vite, Three.js |
| Backend | Node.js, Express, SQLite |
| Daten | JSON-Dateien (datengetrieben) |
| Betrieb | Docker, GHCR, Portainer |

## 🚀 Deployment (geplant)

- 🐳 Image: `ghcr.io/jbkunama1/hai-beetschwestern:latest` (Build per GitHub Actions bei Push auf `main`)
- 📦 Portainer-Stack `hai-beetschwestern`, ohne Traefik
- 🔌 Port per Umgebungsvariable, Standard `8090`
- 💾 Volume: `/opt/hai-beetschwestern:/data`
- 🔐 Keine Geheimnisse im Repository, nur `.env.example`

## 📝 Entwicklung

Die Entwicklung erfolgt über KI-Prompts:

| Datei | Inhalt |
|---|---|
| 📜 [`PROMPT.md`](PROMPT.md) | Hauptprompt für das komplette Spiel |
| 💰 [`PROMPT_WIRTSCHAFT.md`](PROMPT_WIRTSCHAFT.md) | Optionale Erweiterung: Wochenmarkt, Verarbeitung, Gartenbesuche, Kosten, Finanzübersicht (Abschnitte einzeln umsetzbar) |
| 🔊 [`PROMPT_SOUND.md`](PROMPT_SOUND.md) | Optionale Erweiterung: UI-Töne, Garten- und Umgebungsgeräusche, Musik, Stimm-Laute von Flora & Rosa (prozedural, ohne Audiodateien lauffähig) |
| 🏘️ [`PROMPT_NACHBARSCHAFT.md`](PROMPT_NACHBARSCHAFT.md) | Optionale Erweiterung in einer Ausbaustufe: 5 Nachbarn mit Herzen & Pinnwand, Gartencafé, 4 Jahreszeiten-Events (setzt Wirtschaft voraus) |
| 🏫 [`PROMPT_SCHULMODUS.md`](PROMPT_SCHULMODUS.md) | Optionale Erweiterung: Schulmodus mit Lehrkraft-Bereich, Klassencodes (DSGVO-konform, nur Spitznamen), Unterrichts-Aufträgen, Lernmodus, Beamer-Ansicht und Export |
| 🎨 [`PROMPT_GRAFIK.md`](PROMPT_GRAFIK.md) | Optionale Erweiterung: Gartengrafik-Upgrade nur für die 3D-Gartenszene (CC0-Modelle, Shader-Gras, Licht, Wasser, Post-Processing, Grafikstufen) – Menüs und UI bleiben unverändert |
