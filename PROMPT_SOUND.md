# hAI.BeetSchwestern – Erweiterungsprompt: Sound & Töne

Optionaler Zusatz zu [`PROMPT.md`](PROMPT.md). Abschnitte können einzeln umgesetzt werden.

```text
Erweitere das bestehende Spiel „hAI.BeetSchwestern“ um ein vollständiges
Audio-System. Bestehende Funktionen, Daten und Spielstände bleiben unverändert.

## Grundprinzip
- Alle Töne funktionieren sofort ohne externe Audiodateien: UI-Sounds,
  Effekte und Musik werden prozedural in Godot erzeugt (AudioStreamGenerator,
  Synthese per GDScript)
- Optional können echte Audiodateien (CC0-Lizenz, z. B. von Kenney.nl,
  Freesound, Pixabay) in game/assets/audio/ (OGG/WAV) abgelegt werden;
  sind sie vorhanden, ersetzen sie automatisch den prozeduralen Klang
- Zuordnung in game/data/audio.json (id, datei, fallback, lautstärke,
  variationen, kategorie); neue Sounds ohne Codeänderung ergänzbar

## 1. UI-Töne
- Klick, Hover, Menü öffnen/schließen, Tab-Wechsel
- Objekt platzieren (je Material: Holz, Stein, Kies, Erde, Metall)
- Drehen, Löschen, Rückgängig, Fehler (z. B. nicht genug Geld)
- Freischaltung, Level-Aufstieg, Auftrag erledigt (kurze Fanfare)
- Geld-Einnahme (Münzen), Ausgabe (dezenter Ton)

## 2. Garten- und Aktionsgeräusche
- Säen, Gießen (Gießkanne/Schlauch), Graben, Ernten, Rasenmähen, Schneiden
- Pflanze wächst in nächste Stufe (sanftes „Pling“)
- Verarbeitung: Kochen, Saftpresse, Trocknen, Station fertig
- Tiere: Hühner, Bienensummen am Bienenstock, Frösche am Teich
- Wasser: Brunnen, Bachlauf, Wasserfall – lauter, je näher die Kamera ist
  (räumlicher 3D-Sound über AudioStreamPlayer3D)

## 3. Umgebung (Ambient)
- Tageszeit: Vogelzwitschern am Morgen, Grillen am Abend, Eulen/Stille nachts
- Wetter: Regen (leicht/stark), Gewitter mit Donner, Wind, Sturm
- Jahreszeiten: Frühling lebhaft, Sommer Insekten, Herbst Laubrascheln,
  Winter gedämpft
- Besucher: Gemurmel, Schritte auf verschiedenen Untergründen, Lachen
- Ambient-Ebenen werden weich ineinander überblendet (Crossfade)

## 4. Musik
- Ruhige, entspannte Cozy-Musik (Akustikgitarre, Piano, Glockenspiel, Flöte)
- Eigene Stimmung je Jahreszeit und Tageszeit
- Adaptiv: Bau-Modus ruhiger, Markttag lebhafter, Gartenschau festlich
- Nahtlose Schleifen, sanfte Übergänge, keine harten Wechsel
- Prozedural erzeugte Melodien als Fallback (Tonleiter, Akkordfolgen)

## 5. Flora & Rosa
- Kurze „Stimm-Laute“ beim Sprechen (wie Animal Crossing): Flora höher und
  fröhlich, Rosa wärmer und ruhiger; Textanzeige im Tippeffekt passend dazu
- Eigener Jingle beim Erscheinen

## 6. Einstellungen
- Getrennte Regler: Gesamt, Musik, Umgebung, Effekte, UI, Stimmen
- Stumm-Taste (M), Lautstärke in user://settings.cfg gespeichert
- Audio startet erst nach erster Nutzerinteraktion (Browser-Autoplay-Regel)
- Option „Ruhemodus“ für Unterricht: nur leise UI-Töne
- Ton wird pausiert, wenn der Browser-Tab nicht aktiv ist

## Technik
- Audio-Manager als Autoload in game/scripts/audio_manager.gd
  (Audio-Busse je Kanal, Pooling, Crossfade, räumlicher Sound)
- Godot-Audio-Busse: Master, Musik, Umgebung, Effekte, UI, Stimmen
- Leichte Zufallsvariation bei Tonhöhe/Lautstärke, damit sich nichts
  wiederholt anhört
- Performance: max. Anzahl gleichzeitiger Sounds begrenzen
- README um Abschnitt „Sounds ergänzen“ und Quellen/Lizenzen erweitern
  (CREDITS.md für alle verwendeten Audiodateien)

## Vorgehen
1. Audio-Manager, Einstellungen und audio.json
2. UI-Töne
3. Garten- und Aktionsgeräusche
4. Ambient mit Tageszeit, Wetter, Jahreszeit
5. Musik
6. Stimm-Laute von Flora und Rosa
7. Räumlicher Sound und Feinschliff

Liefere vollständigen, lauffähigen Code ohne Platzhalter und beschreibe kurz
die geänderten Dateien.
```
