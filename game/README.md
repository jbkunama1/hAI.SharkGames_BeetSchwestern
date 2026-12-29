# BeetSchwestern: Mein Traumgarten

**Version:** 1.0.0 (`v1.0`)

Ein entspanntes Cozy-Gartenspiel in Godot 4 (GL Compatibility / WebGL2), in dem du Saison für Saison ein verwildertes Grundstück gemeinsam mit den BeetSchwestern **Flora** (Pflanzen-Expertin) und **Rosa** (Gestalterin) in deinen Traumgarten verwandelst.

## Kernfunktionen
- **Isometrische 3D-Gartenwelt** mit freier Objektplatzierung, Raster-Umschaltung, Drehung, Rückgängig/Wiederholen und Fotomodus (`F`)
- **Tiefgreifende Simulation** von Bodenfeuchte, Nährstoffen, Mischkultur, Wetter, Jahreszeiten und Tag-Nacht-Wechsel
- **Wirtschaftssystem (`W`)**: Wochenmarkt, Lager mit Haltbarkeit, Verarbeitungsstationen, Gartenbesuche, Hofladen, Finanzübersicht & Gartenbank

## Nachbarschaft, Café & Events
Erreichbar über den HUD-Button **„Dorf & Café (N)“** (Taste `N`) oder per Klick auf das gebaute Gartencafé:

### 1. Nachbarschaft & Dorf-Pinnwand
- **5 Nachbar-NPCs** mit Persönlichkeit, Lieblingspflanze und Wunschliste:
  - **Herr Krause** (grummeliger Rentner, Lieblingspflanze: Strauchtomate)
  - **Frau Öztürk** (Imkerin, Lieblingspflanze: Echter Lavendel)
  - **Mia** (Kind, liebt Käfer, Lieblingspflanze: Gartenerdbeere)
  - **Jonas** (Koch, Lieblingspflanze: Basilikum)
  - **Frau Weber** (Vorsitzende des Gartenvereins, Lieblingspflanze: Duftrose)
- **Beziehung (0–5 Herzen)** durch tägliche Gespräche, Geschenke aus dem Lager und erfüllte Wünsche.
- **Meilensteine**: Ab **3 Herzen** wird der individuelle Saatgut-/Produkt-Tausch freigeschaltet; bei **5 Herzen** gibt es eine einmalige Belohnung (seltenes Saatgut/Produkt, Geld & Ruf).
- **Dorf-Pinnwand**: Jeden Montag wechseln 1–3 Bestellungen aus dem Dorf, die aus dem Lager geliefert werden können.

### 2. Gartencafé
- **Baubares Gartencafé** (`gartencafe` in der Kategorie *Wirtschaft*, 180 €, mit Theke, Tischen und Sonnenschirm – bewusst ohne Ausbaustufen).
- **Speisekarte mit 6 Rezepten aus eigener Ernte**: Erdbeerkuchen, Garten-Limonade, Kräutertee, Bunter Gartensalat, Kürbissuppe und Frischer Apfelsaft.
- **Öffnungstage & Trinkgeld**: An eingestellten Besucher-Öffnungstagen bewirtet das geöffnete Café automatisch Gäste; das Trinkgeld steigt direkt mit der aktuellen Gartenbewertung (0,5–5,0 ★).
- **Finanzintegration**: Alle Café-Einnahmen (Umsatz + Trinkgeld) werden automatisch unter der Kategorie `Gartencafé` in die bestehende Finanzübersicht gebucht.

### 3. Jahreszeiten-Events
- **4 Feste pro Jahr** (je einmal jährlich in der passenden Jahreszeit): **Frühlingsfest**, **Grillabend** (Sommer), **Kürbisfest** (Herbst) und **Lichterabend** (Winter).
- Jedes Event prüft 4 Anforderungen (Sitzplätze, Beleuchtung, Deko/Pflanzen, geöffnetes Gartencafé).
- **Bewertung**: **Rosa** bewertet die Dekoration und **Flora** das Essen. Das Ergebnis (1–3 Sterne) bringt Geld, Garten-Ruf, XP und einen Herz-Bonus bei allen Nachbarn.

### Datengetriebene Architektur & Spielstand-Migration
- **Logik & UI**: `scripts/neighbors/neighbors_manager.gd`, `scripts/neighbors/neighbors_ui.gd`
- **JSON-Daten** (ohne Codeänderung erweiterbar) unter `data/neighbors/`:
  - `nachbarn.json` (Nachbarn, Tausch, 5-Herzen-Belohnungen & Pinnwand-Vorlagen)
  - `dialoge.json` (Dialogstufen & Geschenkreaktionen)
  - `cafe-rezepte.json` (6 Café-Rezepte)
  - `events.json` (4 Jahreszeiten-Events & Bewertungszitate)
- **Migration**: Bestehende Spielstände (Schema v1–v3) werden beim Laden automatisch auf Schema v4 migriert – alle Nachbarn starten bei 0 Herzen und der Bauplan für das Gartencafé ist sofort freigeschaltet.

## Grafik & Modelle ergänzen
Die 3D-Gartenszene nutzt eine modulare Stylized-Low-Poly-Render-Pipeline unter `scripts/render/` (inspiriert von *Townscaper*, *Islanders* und *Tiny Glade*):
- **Zentrale Farbpalette (`data/palette.json`)**: Warme, leicht entsättigte Pastellfarben für alle 4 Jahreszeiten (*Frühling*, *Sommer*, *Herbst*, *Winter*), Terrain-Splatting, Himmel, Nebel, Wasser und Farbkorrektur.
- **Modell-Zuordnung (`data/models.json`)**: Ordnet jede Objekt-, Pflanzen- und Deko-ID einer `.glb`-Datei unter `assets/models/` zu (`datei`, `skalierung`, `rotation`, `varianten`, `lod`, `terrain_paint`, `water_surface`, `fallback_type`).
- **Eigene / CC0-Modelle hinzufügen**:
  1. Lade kostenfreie CC0-Asset-Packs (siehe `CREDITS.md`, z. B. Kenney *Nature/Furniture/Food Kit*, Quaternius *Ultimate Nature Pack* / *Stylized Nature MegaKit*, Poly Pizza CC0) im `.glb`-Format herunter.
  2. Entpacke die `.glb`-Dateien in `assets/models/` (z. B. `assets/models/kenney_nature/`).
  3. Trage den `res://assets/models/...`-Pfad in `data/models.json` unter `datei` oder `varianten` ein und führe `pf-godot-import` aus.
  4. Fehlt eine Datei, erzeugt `ProceduralModelFactory` automatisch einen weichen Stylized-Low-Poly-Fallback (abgerundete Kanten, Lathe-Töpfe, deformierte Baumkronen).
- **Qualitätsstufen**: Über das Einstellungsfenster (**Audio** → *Grafikqualität*) lässt sich jederzeit zwischen **Niedrig**, **Mittel**, **Hoch** und **Ultra** wechseln (automatische Erkennung beim Start).

## Mehrspieler Stufe 1 (Asynchron)
Über den HUD-Button **„Online (O)“** (Taste `O`) lassen sich – sofern ein Garten-Server erreichbar ist – asynchrone Gemeinschaftsfunktionen nutzen. Ohne Server bleibt das gesamte Spiel vollständig offline spielbar (der Online-Button wird dann mit dem Hinweis *„Online-Funktionen sind gerade nicht erreichbar.“* ausgegraut).

- **Dauerhaftes Speichern (`SaveStore`)**: Nutzt automatisch `PillowfortStorage`, wenn das Spiel auf Pillowfort läuft, und speichert im selbst gehosteten Browser-/Desktop-Betrieb dauerhaft unter `user://` (IndexedDB).
- **Server-Verbindung (`OnlineService`)**: Im Web-Export wird automatisch `<window.location.origin>/api` verwendet; zusätzlich lässt sich im Einstellungsmenü (**Audio** → *Online-Server*) eine eigene **Server-Adresse** eintragen und prüfen.
- **Gärtnername ohne Konto**: Beim ersten Online-Start wählst du einen Gärtnernamen (3–20 Zeichen, *„Bitte keinen echten Namen verwenden.“*). Es werden keine personenbezogenen Daten erhoben.
- **Garten veröffentlichen**: Lädt einen schreibgeschützten Schnappschuss (`snapshot_version: 1`) samt Vorschaubild (max. 512×288 PNG) hoch, zeigt deinen 6-stelligen Gartencode (kopierbar) und kann optional automatisch 1× pro Spieltag aktualisiert werden.
- **Gärten entdecken & besuchen**: Stöbere nach *Neu*, *Beliebt*, *Zufällig*, gib einen *Gartencode* ein oder öffne deine lokal gespeicherten *Favoriten*. Besuchte Gärten öffnen sich schreibgeschützt in einer eigenen 3D-Besuchsszene (`scenes/online/visit_garden.tscn`) mit freier Kamera (Maus, Tastatur & Gamepad) und einem kurzen Kommentar von Flora oder Rosa.
- **Herzen, Geschenke & Briefkasten**: Vergib 1 Herz pro Garten und Tag, hinterlasse Saatgut/Produkte aus deinem Lager zusammen mit einer von 12 freundlichen Grußnachrichten (`data/online/gift_messages.json`) und hole erhaltene Geschenke im Briefkasten ab.
- **Bestenliste „Schönste Gärten“**: Wöchentliche Rangliste nach Herzen und Sternen mit hervorgehobenem eigenem Platz.
- **Vorbereitung für Stufe 2**: Die Schnittstelle `scripts/online/realtime_interface.gd` bereitet spätere WebSocket-Echtzeitbesuche vor (in Stufe 1 inaktiv).


