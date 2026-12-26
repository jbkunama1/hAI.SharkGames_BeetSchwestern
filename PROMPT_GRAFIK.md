# hAI.BeetSchwestern – Erweiterungsprompt: Gartengrafik-Upgrade

Optionaler Zusatz zu [`PROMPT.md`](PROMPT.md). Betrifft **nur die animierte 3D-Gartenszene** – Menüs und Oberfläche bleiben unverändert. Ziel: weg vom klotzigen Block-/8-Bit-Look hin zu einem weichen, modernen Cozy-Look (Referenz: Townscaper, Islanders, Animal Crossing, Tiny Glade). Abschnitte können einzeln umgesetzt werden.

```text
Überarbeite ausschließlich die Grafik der animierten 3D-Gartenszene des
bestehenden Spiels „hAI.BeetSchwestern“ (Three.js). Die aktuelle Darstellung
im Garten wirkt zu blockig und 8-Bit-artig, weil Objekte aus einfachen
Würfeln bestehen. Ziel ist ein hochwertiger, weicher, moderner
Stylized-Low-Poly-Look im Stil von Townscaper, Islanders und Tiny Glade.

## Wichtig: Was NICHT verändert wird
- Benutzeroberfläche bleibt exakt wie sie ist: Menüs, Panels, Buttons,
  Icons, Schriften, Farben der UI, Glassmorphism-Stil, Layout, Startbildschirm,
  Dialogfenster und Darstellung von Flora und Rosa
- Keine Änderungen an CSS/HTML der UI und an den Modulen in game/client/src/ui/
  und game/client/src/companions/
- Spiellogik, Daten, Bedienung, Tastenkürzel und Spielstände bleiben unverändert
- Geändert wird nur, was im 3D-Canvas der Gartenszene gerendert wird
  (game/client/src/render/)

## 1. Echte 3D-Modelle statt Würfel
- Lade Modelle im glTF/GLB-Format über GLTFLoader (mit Draco-/Meshopt-
  Kompression) aus game/client/public/assets/models/
- Verwende freie CC0-Asset-Packs als Basis, z. B. Kenney „Nature Kit“,
  „Furniture Kit“, „Food Kit“, Quaternius „Ultimate Nature Pack“,
  „Stylized Nature MegaKit“, Poly Pizza (nur CC0)
- Zuordnung Objekt-ID → Modell in game/data/models.json (datei, skalierung,
  rotation, varianten, lod); fehlt ein Modell, greift ein verbesserter
  prozeduraler Fallback (siehe 2.)
- Lade-Manager mit Caching und Lazy Loading; Ladefortschritt über die
  bestehende Ladeanzeige ausgeben (keine neue UI gestalten)
- Lizenzen aller Modelle in CREDITS.md dokumentieren

## 2. Prozedurale Modelle in hoher Qualität (Fallback)
Wo keine Datei existiert, keine Würfel, sondern weiche Formen erzeugen:
- Abgerundete Kanten (RoundedBoxGeometry), Lathe-Geometrie für Töpfe,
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
- Gras als instanziertes Shader-Gras (zehntausende Halme via
  InstancedMesh), das sich im Wind wiegt und bei Spielerbewegung zur
  Seite biegt; Distanz-LOD
- Wege und Beete mit leicht erhöhten, abgerundeten Rändern

## 4. Licht & Schatten
- Physikalisch basiertes Rendering (MeshStandardMaterial) oder ein
  einheitlicher Toon-/Stylized-Shader – konsequent für alle Objekte
- Weiche Schatten (PCFSoftShadowMap), Cascaded Shadow Maps für große Gärten
- HDRI-Umgebungslicht (z. B. Poly Haven, CC0) für natürliche Reflexionen
- Dynamische Sonne nach Tageszeit: warmes Morgen- und Abendlicht, blaue
  Stunde, Nacht mit Mond; Himmel mit Sky-Shader und Wolken
- Punktlichter für Lichterketten, Laternen, Fackeln (Anzahl begrenzen,
  ggf. Fake-Glow-Sprites)

## 5. Post-Processing
- EffectComposer bzw. „postprocessing“-Bibliothek:
  SSAO/N8AO (weiche Kontaktschatten), Bloom (Lichter, Wasser-Glitzern),
  Tilt-Shift/Depth of Field (Miniatur-Look), Farbkorrektur/LUT je Jahreszeit,
  leichte Vignette, SMAA-Kantenglättung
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
- InstancedMesh für alle wiederholten Objekte, LOD, Frustum Culling,
  Texturatlas, KTX2-Texturen
- Zielwert: 60 FPS auf Mittelklasse-Laptop, mind. 30 FPS auf „Niedrig“
- Grafikstufe in den bestehenden Einstellungen als zusätzliche Auswahl im
  vorhandenen Stil ergänzen (kein UI-Redesign); FPS-Anzeige nur im Debug-Modus

## Technik
- Neue Module: game/client/src/render/{assets,materials,shaders,
  postfx,terrain,vegetation,water,particles}/
- Bestehende Render-Schnittstelle beibehalten, damit Spiellogik nicht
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
