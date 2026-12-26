# hAI.BeetSchwestern – Erweiterungsprompt: Nachbarschaft, Café & Events

Optionaler Zusatz zu [`PROMPT.md`](PROMPT.md). Baut idealerweise auf [`PROMPT_WIRTSCHAFT.md`](PROMPT_WIRTSCHAFT.md) auf; Abschnitte können einzeln umgesetzt werden.

```text
Erweitere das bestehende Spiel „hAI.BeetSchwestern“ um eine lebendige
Nachbarschaft, ein Gartencafé, Events und neue Grundstücke. Bestehende
Funktionen, Daten und Spielstände bleiben unverändert und kompatibel.

## 1. Nachbarschaft
- Ein kleines Dorf rund um den Garten mit 8–10 Nachbar-NPCs, jeweils mit
  Name, Persönlichkeit, Lieblingspflanze, Lieblingsstil und eigenem Garten
  (z. B. der grummelige Rentner Herr Krause, die Imkerin Frau Öztürk,
  das Kind Mia, das alles über Käfer wissen will)
- Beziehungswerte (0–10 Herzen) durch Gespräche, Geschenke und Hilfe
- Nachbarn stellen Wünsche und Bestellungen („3 Gläser Honig bis Freitag“)
- Tauschhandel: Setzlinge, Saatgut und Produkte tauschen statt kaufen
- Nachbarschaftshilfe: bei hohen Herzen helfen Nachbarn beim Gießen
  oder leihen Werkzeug
- Dorf-Pinnwand mit Aufträgen, Neuigkeiten und Wettbewerben
- Dialoge als JSON in game/data/neighbors/, einfach erweiterbar

## 2. Gartencafé & Hofladen
- Baubares Café mit Theke, Tischen, Sonnenschirmen; ausbaubar in 3 Stufen
- Speisekarte aus eigenen Zutaten (Kuchen, Limonade, Kräutertee, Salat)
- Gäste haben Wünsche, Wartezeit und Zufriedenheit; Trinkgeld bei guter
  Atmosphäre (Pflanzen, Beleuchtung, Aussicht auf den Teich)
- Preise selbst festlegen; Tagesabrechnung mit Gewinn
- Optional Personal einstellen

## 3. Events
- Buchbare Events mit Vorbereitung und Bewertung:
  Gartenfest, Grillabend, Hochzeit, Geburtstag, Fotoshooting, Yoga im Garten,
  Laternenfest, Kürbisfest, Weihnachtsmarkt
- Jedes Event hat Anforderungen (z. B. Hochzeit: Pavillon, 20 Sitzplätze,
  Rosenbogen, Lichterketten, weiße Blumen)
- Rosa bewertet die Dekoration, Flora das Essen aus dem Garten
- Erfolg bringt Geld, Ruf und seltene Belohnungen (Objekte, Saatgut)
- Event-Kalender mit Jahreszeit-Festen und Dorf-Wettbewerben
  („Schönster Vorgarten“, „Größter Kürbis“)

## 4. Neue Grundstücke
- Weitere Spielorte freischaltbar, jeweils mit eigenen Bedingungen:
  Stadtbalkon (wenig Platz, Kübel, vertikales Gärtnern),
  Schrebergarten (Vereinsregeln), Hanggrundstück (Terrassen, Erosion),
  Seegrundstück (Feuchtigkeit, Wasserpflanzen), Bauernhof (große Fläche, Tiere)
- Klimaunterschiede: Sonne, Wind, Frostgefahr, Boden je Grundstück
- Zwischen Gärten wechseln; jeder Garten hat eigenen Spielstand-Bereich

## 5. Garten-Entwicklungsstufen
- Stufen: Wildnis → Schrebergarten → Familiengarten → Hofgarten → Schaugarten
- Jede Stufe hat Ziele (Sterne, Ruf, Biodiversität) und schaltet Fläche,
  Objekte und Funktionen frei
- Feierliche Aufstiegsszene mit Flora und Rosa

## Technik
- Neue Module: game/client/src/core/neighbors/, cafe/, events/, plots/
- NPC-Tagesablauf als einfacher Zeitplan (Zuhause, Spaziergang, Café, Markt)
- Daten als JSON: Nachbarn, Dialoge, Rezepte Café, Events, Grundstücke
- Spielstand-Migration für alte Spielstände
- README um die neuen Funktionen ergänzen

## Vorgehen
1. Datenmodell (Nachbar, Beziehung, Event, Grundstück, Stufe)
2. Nachbarn mit Dialogen, Herzen, Wünschen, Pinnwand
3. Gartencafé und Hofladen
4. Events mit Anforderungen und Bewertung
5. Neue Grundstücke und Klima
6. Entwicklungsstufen
7. Balancing und Feinschliff

Liefere vollständigen, lauffähigen Code ohne Platzhalter und beschreibe kurz
die geänderten Dateien.
```
