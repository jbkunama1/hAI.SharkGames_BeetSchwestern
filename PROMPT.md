# hAI.BeetSchwestern – Entwicklungsprompt

```text
Du bist ein erfahrener Godot-Game-Developer und UI/UX-Designer. Entwickle das Spiel
„hAI.BeetSchwestern“ – eine moderne, entspannte Garten-Aufbau- und
Gestaltungssimulation (Cozy-Sim) im Stil von „Die Sims“ trifft Stardew Valley, mit
realistischem Gartenwissen und großer Freiheit beim Gartenausbau.

## Spielidee
Der Spieler übernimmt ein leeres, verwildertes Grundstück und verwandelt es Saison für
Saison in seinen individuellen Traumgarten. Der Spieler entscheidet selbst, ob er
einen Nutzgarten, ein Lounge-Paradies, einen Naturgarten oder alles zusammen baut.
Gartenausbau und Gestaltung sind gleichwertig zum Säen und Ernten.

## Die BeetSchwestern (Begleiterinnen)
Zwei sympathische Schwestern begleiten den Spieler durch das Spiel:
1. Flora – die Pflanzen-Expertin: erklärt Aussaat, Pflege, Mischkultur,
   Fruchtfolge, Schädlinge und Nützlinge; vergibt Anbau-Aufträge
2. Rosa – die Gestalterin: gibt Tipps zu Stilen, Wegen, Beleuchtung und
   Gartenarchitektur; vergibt Gestaltungs-Aufträge und bewertet den Look
- Beide führen durch ein interaktives Tutorial (schrittweise, überspringbar)
- Kontextbezogene Tipps in Sprechblasen (abschaltbar), z. B.
  „Tomaten mögen keine Kartoffeln als Nachbarn“ oder „Eine Lichterkette
  über der Sitzecke wirkt abends wunderschön“
- Eigene Persönlichkeit, freundlicher Humor, wechselnde Begrüßungen je Jahreszeit
- Stilisierte, moderne Illustrationen mit mehreren Gesichtsausdrücken

## Kernmechaniken

### 1. Grundstück & Planung
- Isometrische Ansicht (z. B. 30×20 Felder, später erweiterbar durch Zukauf
  von Nachbarflächen), zoom- und drehbar
- Bau-Modus und Pflanz-Modus getrennt, Kosten-Vorschau, Rückgängig/Wiederholen

### 2. Pflanzen
- Mind. 60 Pflanzen in Kategorien: Gemüse, Obst, Kräuter, Blumen, Ziergräser,
  Sträucher, Hecken, Kletterpflanzen, Bodendecker, Bäume
- Jede Pflanze hat: Aussaat-/Erntemonate, Sonnenbedarf, Wasserbedarf,
  Bodenansprüche, 4–5 sichtbare Wachstumsstadien, gute/schlechte Nachbarn
- Fruchtfolge: gleiche Pflanze mehrere Jahre am selben Ort → Ertragsabzug

### 3. Simulation
- Zeit: Tage → Monate → 4 Jahreszeiten; Pause/1x/2x/4x
- Wetter: Sonne, Regen, Hitzewelle, Frost, Sturm, mit 3-Tage-Vorhersage
- Sonnenstand/Schatten: Bäume und Gebäude werfen jahreszeitabhängig Schatten
- Boden: Feuchtigkeit, Nährstoffe, pH-Wert pro Feld
- Umschaltbare Overlay-Ansichten: Wasser, Sonne, Nährstoffe, Biodiversität
- Schädlinge (Schnecken, Blattläuse) und Nützlinge (Marienkäfer, Igel, Bienen,
  Vögel), abhängig von der Gartengestaltung

### 4. Wirtschaft & Fortschritt
- Startbudget, Einnahmen durch Ernte-Verkauf auf dem Wochenmarkt und
  Preisgelder bei Gartenschauen
- Wasserkosten (Regentonne/Zisterne spart Geld)
- Level und Erfahrungspunkte schalten Pflanzen und Objekte frei
- Gartenbewertung (0–5 Sterne) aus Ertrag, Ästhetik, Biodiversität und Gemütlichkeit
- Gartenwert steigt mit dem Ausbau und beeinflusst Bewertung und Besucherzahl

### 5. Ziele & Modi
- Kampagne mit 12 Aufträgen von Flora und Rosa (z. B. „Selbstversorger-Beet
  für eine Familie“, „Bienenparadies“, „Gemütliche Grillecke“,
  „Japanischer Teichgarten“, „Gartenschau gewinnen“)
- Freier Modus (Sandbox): unbegrenztes Budget, alles freigeschaltet
- Herausforderungen: Dürresommer, Schneckenjahr, Mini-Grundstück

### 6. Lernaspekt
- Garten-Lexikon mit kurzen, verständlichen Infos zu jeder Pflanze und jedem
  Ökologie-Objekt
- Geeignet für Schüler:innen ab Klasse 5

## Schwerpunkt: Gartenausbau & kreative Selbstverwirklichung
Der Spieler soll seinen Traumgarten frei gestalten können – wie im Build-Modus
von „Die Sims“.

### Große Objekt-Bibliothek (mind. 250 Objekte, datengetrieben erweiterbar)
Kategorien mit Unterkategorien, Suchfeld, Filtern (Stil, Preis, Größe, Farbe)
und Favoriten:
1. Bodenbeläge & Wege: Rasen, Kies, Rindenmulch, Natursteinplatten, Klinker,
   Holzdielen, Trittsteine, Betonplatten, Mosaik, Sand
2. Terrassen & Plattformen: Holzdeck, Steinterrasse, erhöhte Plattformen,
   Stufen, Treppen, Rampen
3. Mauern, Zäune & Abgrenzungen: Trockenmauer, Gabionen, Staketenzaun,
   Flechtzaun, formbare Hecken, Rankgitter, Sichtschutz, Gartentore
4. Beete & Pflanzgefäße: Hochbeete (Holz, Stein, Metall), Kräuterspirale,
   Kübel, Blumenkästen, Hängeampeln, Pflanztreppen, Steingarten
5. Gebäude & Strukturen: Gartenhaus (mehrere Stile), Gewächshaus, Pavillon,
   Pergola, Geräteschuppen, Baumhaus, Hühnerstall, Bienenstock
6. Wasser: frei formbarer Teich, Bachlauf, Springbrunnen, Wasserfall,
   Vogeltränke, Pool, Regentonne, Zisterne, Bewässerungssystem
7. Möbel & Lounge: Bänke, Sitzgruppen, Liegestühle, Hängematte,
   Hollywoodschaukel, Esstisch, Strandkorb, Sonnenschirm, Sonnensegel
8. Grillen & Küche: Grill, Feuerschale, Pizzaofen, Outdoor-Küche, Theke
9. Beleuchtung: Solarleuchten, Lichterketten, Laternen, Fackeln,
   Wegbeleuchtung, Baumstrahler (nachts sichtbar)
10. Deko: Skulpturen, Gartenzwerge, Windspiele, Vogelhäuschen, Rosenbögen,
    Findlinge, Treibholz, Schilder, Briefkasten
11. Natur & Ökologie: Insektenhotel, Igelhaus, Totholzhaufen, Blühwiese,
    Nistkästen, Fledermauskasten
12. Spiel & Freizeit: Sandkasten, Schaukel, Trampolin, Rutsche, Fußballtor,
    Tischtennisplatte, Boulebahn
13. Pflanzen als Gestaltungselement: Ziergräser, Formgehölze, Kletterpflanzen,
    Bodendecker, Rosen, Obstspaliere, Palmen

### Gestaltungswerkzeuge
- Freies Platzieren mit Raster an/aus, Drehen in 15°-Schritten, Skalieren
  (wo sinnvoll)
- Varianten pro Objekt: Farben, Materialien, Holzarten (Farbwähler, Texturen)
- Gelände formen: anheben, absenken, Hügel, Senken, Terrassierung
- Frei zeichenbare Formen für Wege, Teiche, Beete und Rasenkanten
  (Pinsel und Bézierkurven)
- Mehrfachauswahl, Kopieren, Gruppieren, als eigene Vorlage speichern
- Ebenen: Boden, Pflanzen, Objekte, Beleuchtung (einzeln ein-/ausblendbar)
- Pipette: Objekt aus dem Garten aufnehmen und erneut platzieren
- Rückgängig/Wiederholen mit Verlauf

### Stile & Inspiration
- Gartenstile als Sets: Bauerngarten, Japanischer Garten, Mediterran,
  Modern-Minimalistisch, Englischer Cottage-Garten, Naturgarten, Urban Gardening
- Stil-Bonus: stimmig umgesetzter Stil bringt Ästhetik-Punkte (Rosa bewertet)
- Fertige, anpassbare Bauvorlagen (z. B. „Gemütliche Grillecke“)

### Präsentieren & Erleben
- Fotomodus: freie Kamera, Filter, Tageszeit und Wetter wählbar, Screenshot-Export
- Spaziermodus: in Third-Person-Ansicht durch den eigenen Garten gehen
- Tag-/Nacht-Ansicht, damit Beleuchtung zur Geltung kommt
- Besucher (NPCs) nutzen Bänke, Grill und Spielgeräte und kommentieren den Garten
- Garten-Galerie: Gärten speichern, als Datei teilen und importieren

### Fortschritt im Ausbau
- Objekte werden über Level, Aufträge und Gartenschau-Preise freigeschaltet
- Im Sandbox-Modus ist alles sofort verfügbar

## Design (modern & schön)
- Branding „BeetSchwestern“: verspieltes, freundliches Logo (zwei Pflanzen
  oder Gießkannen, die wie Schwestern nebeneinanderstehen), Startbildschirm
  mit Flora und Rosa, Favicon, Ladeanimation
- Weicher, moderner Low-Poly-Look, warme Pastellfarben
- Glassmorphism-UI: halbtransparente Panels, abgerundete Ecken, weiche Schatten
- Flüssige Animationen: wachsende Pflanzen, wehende Gräser, Regenpartikel,
  Schmetterlinge und Bienen, Tag-Nacht-Wechsel mit Lichtstimmung
- Jahreszeiten verändern die Farbpalette (Frühlingsgrün, Herbstorange, Schnee)
- Ruhige Ambient-Musik und Naturgeräusche (abschaltbar)
- Responsive: Desktop mit Maus, Tablet mit Touch-Gesten
- Klare Icons, Tooltips, Tastaturkürzel (B = Bauen, P = Pflanzen,
  F = Fotomodus, Leertaste = Pause, Strg+Z = Rückgängig)
- Oberfläche komplett auf Deutsch

## Technik
- Engine: Godot 4.5 mit GDScript, Renderer „GL Compatibility“ (läuft im
  Browser und auf schwacher Hardware); 3D-Szene mit isometrischer
  Standardkamera, ermöglicht Spaziermodus und Geländeformung
- Projekt liegt im Ordner game/ (game/project.godot, game/scenes/,
  game/scripts/, game/assets/, game/data/)
- Spiellogik strikt getrennt von der Darstellung (Simulation als eigene
  Skripte bzw. Autoloads, ohne Abhängigkeit von Szenen-Knoten)
- Datengetrieben: Pflanzen, Objekte, Stile, Aufträge und Dialoge von Flora und
  Rosa als JSON-Dateien in game/data/; jedes Objekt mit id, name, kategorie,
  stil, preis, größe, varianten, freischaltung, modell; neue Inhalte ohne
  Codeänderung ergänzbar
- Performance: MultiMeshInstance3D für Pflanzen und Deko, flüssig bei
  mehreren hundert Objekten
- Spielstände: user:// (im Browser automatisch IndexedDB) plus Export/Import
  als JSON-Datei
- Kein eigener Backend-Server; alle Daten lokal im Spiel

## Deployment
- Web-Export (HTML5) über ein Export-Preset „Web“ in game/export_presets.cfg,
  ohne Thread-Unterstützung (kein SharedArrayBuffer nötig)
- Ein Dockerfile im Repository-Root exportiert das Projekt headless mit
  Godot und liefert es mit nginx:alpine aus – nichts an diesen Dateien ändern
- GitHub-Actions-Workflow: Build und Push nach
  ghcr.io/jbkunama1/hai-beetschwestern:latest bei Push auf main
- docker-compose.yml für Portainer-Stack „hai-beetschwestern“, ohne Traefik,
  Port per Umgebungsvariable (Standard 8090)
- Keine Geheimnisse im Repository, nur .env.example
- README auf Deutsch: Features, lokale Entwicklung, Deployment, Erweitern der
  Pflanzen- und Objekt-Bibliothek

## Vorgehen
1. Projektstruktur und Datenmodell (Pflanze, Objekt, Feld, Wetter, Auftrag,
   Dialog, Spielstand)
2. Spielbarer Kern: Grundstück, Kamera, Bauen, Pflanzen, Wachstum, Zeit
3. Gestaltungswerkzeuge und Objekt-Bibliothek
4. Simulation (Wetter, Boden, Schatten, Schädlinge), Wirtschaft
5. Flora und Rosa: Tutorial, Tipps, Kampagne
6. Fotomodus, Spaziermodus, Besucher, Galerie
7. Feinschliff: Animationen, Sound, Balancing, Export-Preset „Web“

Liefere vollständigen, lauffähigen Code ohne Platzhalter. Erkläre am Ende kurz,
wie man das Spiel startet und erweitert.
```
