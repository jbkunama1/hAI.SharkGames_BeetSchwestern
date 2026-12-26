# hAI.BeetSchwestern – Erweiterungsprompt: Gartengrafik-Upgrade

Optionaler Zusatz zu [`PROMPT.md`](PROMPT.md). Betrifft **nur die animierte 3D-Gartenszene** – Menüs und Oberfläche bleiben unverändert. Ziel: weg vom klotzigen Block-/8-Bit-Look hin zu einem weichen, modernen Cozy-Look (Referenz: Townscaper, Islanders, Animal Crossing, Tiny Glade). Abschnitte können einzeln umgesetzt werden.

```text
Überarbeite ausschließlich die Grafik der animierten 3D-Gartenszene des
bestehenden Godot-Spiels „hAI.BeetSchwestern“ (Godot 4.5, GDScript). Die aktuelle Darstellung
im Garten wirkt zu blockig und 8-Bit-artig, weil Objekte aus einfachen
Würfeln bestehen. Ziel ist ein hochwertiger, weicher, moderner
Stylized-Low-Poly-Look im Stil von Townscaper, Islanders und Tiny Glade.

## Wichtig: Was NICHT verändert wird
- Benutzeroberfläche bleibt exakt wie sie ist: Menüs, Panels, Buttons,
  Icons, Schriften, Farben der UI, Glassmorphism-Stil, Layout, Startbildschirm,
  Dialogfenster und Darstellung von Flora und Rosa
- Keine Änderungen an UI-Szenen, Control-Knoten, Themes und HUD-Skripten
  (z. B. garden_hud, title_screen, Einstellungsdialoge)
- Spiellogik, Daten, Bedienung, Tastenkürzel und Spielstände bleiben unverändert
- Geändert wird nur, was in der 3D-Gartenszene gerendert wird
  (garden_world und zugehörige 3D-Knoten, Materialien, Shader)

## 1. Echte 3D-Modelle statt Würfel
- Importiere Modelle im glTF/GLB-Format über den Godot-Importer
  aus game/assets/models/ (als PackedScene instanziieren)
- Verwende freie CC0-Asset-Packs als Basis, z. B. Kenney „Nature Kit“,
  „Furniture Kit“, „Food Kit“, Quaternius „Ultimate Nature Pack“,
  „Stylized Nature MegaKit“, Poly Pizza (nur CC0)
- Zuordnung Objekt-ID → Modell in game/data/models.json (datei, skalierung,
  rotation, varianten, lod); fehlt ein Modell, greift ein verbesserter
  prozeduraler Fallback (siehe 2.)
- Laden per ResourceLoader.load_threaded_request mit Caching; Ladefortschritt über die
  bestehende Ladeanzeige ausgeben (keine neue UI gestalten)
- Lizenzen aller Modelle in CREDITS.md dokumentieren

## 2. Prozedurale Modelle in hoher Qualität (Fallback)
Wo keine Datei existiert, keine Würfel, sondern weiche Formen erzeugen:
- Abgerundete Formen per SurfaceTool/ArrayMesh, Rotationskörper für Töpfe,
  Vasen, Stämme; Kugel-Cluster mit Noise-Verformung für Baumkronen,
  Büsche und Hecken
- Pflanzen aus mehreren Blatt-Ebenen (gekreuzte Planes mit Alpha-Textur),
  Blüten als Instanzen; jede Wachstumsstufe sichtbar unterschiedlich
- Zufallsvariation pro Instanz (Größe, Drehung, Farbton ±5 %), damit
  nichts geklont wirkt
- Holz, Stein, Kies mit leichter Geometrie-Unregelmäßigkeit

## 3. Gelände & Boden
- Weiches Terrain-Mesh statt Kachel-Raster; Raster nur im Bau-Modus als
  dezentes Overlay einblenden
- Texture-Splatting/Blending zwischen Rasen, Erde, Kies, Sand, Weg
  (weiche Übergänge, keine harten Kanten)
- Gras als Shader-Gras (zehntausende Halme via
  MultiMeshInstance3D), das sich im Wind wiegt und bei Spielerbewegung zur
  Seite biegt; Distanz-LOD
- Wege und Beete mit leicht erhöhten, abgerundeten Rändern

## 4. Licht & Schatten
- StandardMaterial3D (PBR) oder ein
  einheitlicher Toon-/Stylized-ShaderMaterial – konsequent für alle Objekte
- Weiche Schatten über DirectionalLight3D mit PSSM-Splits (soweit im
  Compatibility-Renderer verfügbar)
- WorldEnvironment mit Panorama-Himmel bzw. HDRI (z. B. Poly Haven, CC0)
- Dynamische Sonne nach Tageszeit: warmes Morgen- und Abendlicht, blaue
  Stunde, Nacht mit Mond; Himmel mit Sky-Shader (ProceduralSkyMaterial oder eigener Shader) und Wolken
- Punktlichter für Lichterketten, Laternen, Fackeln (Anzahl begrenzen,
  ggf. Fake-Glow-Sprites)

## 5. Post-Processing
- Über WorldEnvironment bzw. Fullscreen-Shader (Compatibility-tauglich):
  Glow/Bloom (Lichter, Wasser-Glitzern), weiche Kontaktschatten per Fake-AO,
  Tilt-Shift/Depth of Field (Miniatur-Look), Farbkorrektur/LUT je Jahreszeit,
  leichte Vignette, MSAA/FXAA-Kantenglättung
- Jeder Effekt einzeln abschaltbar

## 6. Animation & Leben
- Vertex-Shader-Wind für Bäume, Büsche, Blumen, Gras
- Wasser-Shader mit Wellen, Reflexion, Uferschaum, Kaustiken
- Sanfte „Pop-in“-Animation beim Platzieren (Squash & Stretch), Staubwolke
- Wachstum als weicher Übergang zwischen Stufen
- Partikel: Pollen, Blätter im Herbst, Schneeflocken, Regentropfen mit
  Spritzern, Glühwürmchen nachts
- Tiere (Bienen, Schmetterlinge, Vögel) mit einfachen Animationen

## 7. Farbe & Stil
- Einheitliche Farbpalette (Pastell, warm, leicht entsättigt) als
  zentrale Datei game/data/palette.json; alle 3D-Materialien der
  Gartenszene nutzen sie (UI-Farben bleiben unverändert)
- Jahreszeiten färben Laub, Gras und Licht weich um
- Keine reinen Primärfarben, keine harten Schwarz-Kontraste
- Optional dezente Outlines (Sobel/Inverted Hull) für Lesbarkeit

## 8. Performance & Qualitätsstufen
- Grafikstufen: Niedrig (Schulrechner/Tablet), Mittel, Hoch, Ultra –
  automatische Erkennung beim Start, manuell änderbar
- MultiMeshInstance3D für alle wiederholten Objekte, Mesh-LOD, Sichtbarkeitsbereiche,
  Texturatlas, komprimierte Texturen (VRAM-Kompression für Web)
- Zielwert: 60 FPS auf Mittelklasse-Laptop, mind. 30 FPS auf „Niedrig“
- Einzige erlaubte UI-Ergänzung: Grafikstufe als zusätzliche Auswahl in den
  bestehenden Einstellungen, exakt im vorhandenen Stil
  (kein UI-Redesign); FPS-Anzeige nur im Debug-Modus

## Technik
- Neue Ordner: game/scripts/render/, game/shaders/, game/assets/models/,
  game/assets/textures/ (Terrain, Vegetation, Wasser, Partikel als eigene Skripte)
- Bestehende Schnittstelle von garden_world beibehalten, damit Spiellogik nicht
  angepasst werden muss
- README um Abschnitt „Grafik & Modelle ergänzen“ erweitern

## Vorgehen
1. Lade-Manager, models.json und palette.json
2. Licht, Schatten, HDRI und Himmel
3. Terrain mit Texture-Blending und Shader-Gras
4. Modelle einbinden bzw. prozedurale Fallbacks ersetzen
5. Wind, Wasser, Partikel, Platzier-Animationen
6. Post-Processing
7. Qualitätsstufen und Performance-Optimierung

Liefere vollständigen, lauffähigen Code ohne Platzhalter, beschreibe die
geänderten Dateien und liste auf, welche CC0-Asset-Packs ich herunterladen
und wohin ich sie entpacken muss.
```
