# hAI.BeetSchwestern – Erweiterungsprompt: Wirtschaftssystem

Optionaler Zusatz zu [`PROMPT.md`](PROMPT.md). Einzelne Abschnitte (4.1–4.6) können unabhängig voneinander umgesetzt werden.

```text
Erweitere das bestehende Spiel „hAI.BeetSchwestern“ um ein Wirtschaftssystem.
Bestehende Funktionen, Daten und Spielstände bleiben unverändert und kompatibel.
Ersetze den bisherigen Abschnitt „Wirtschaft & Fortschritt“ durch folgendes:

### 4. Wirtschaftssystem
Gärtnern und Gestalten sind wirtschaftlich verknüpft: Ernte und Verarbeitung
bringen Grundeinnahmen, ein schöner Garten lockt zahlende Besucher an.

#### 4.1 Wochenmarkt
- Marktstand mit Verkaufsfenster (z. B. jeden Samstag im Spiel)
- Dynamische Preise je Produkt: Saison (Erdbeeren im Juni günstig, im April
  teuer), Nachfrage (sinkt bei Überangebot, erholt sich mit der Zeit),
  zufällige Marktereignisse („Kürbis-Hype vor Halloween“)
- Qualitätsstufen (Bronze/Silber/Gold) abhängig von Pflege, Boden und
  Mischkultur; Bio-Bonus ohne Kunstdünger; Seltenheitsbonus für alte Sorten
- Preisdiagramm der letzten Wochen und Lager mit Haltbarkeit (Frischware verdirbt)

#### 4.2 Verarbeitung
- Verarbeitungsstationen als baubare Objekte: Gartenküche (Marmelade, Chutney,
  Kuchen), Kräutertrockner (Tee, Kräutersalz), Saftpresse, Bienenstock (Honig),
  Hühnerstall (Eier), Bindetisch (Blumensträuße), Anzuchtbereich (Setzlinge, Saatgut)
- Rezepte als JSON (Zutaten, Dauer, Ertrag, Verkaufswert)
- Verarbeitete Produkte sind länger haltbar und deutlich wertvoller
- Stationen sind ausbaubar (Stufe 1–3: schneller, mehr Kapazität)

#### 4.3 Gartenbesuche
- Öffnungstage festlegen; Eintrittspreis einstellbar
- Besucherzahl und Zufriedenheit hängen ab von: Gartenbewertung, Stil-Bonus,
  Sitzplätzen, Wegen, Beleuchtung (Abendöffnung), Sauberkeit, Wetter
- Zu hoher Eintritt senkt Besucherzahl und Ruf
- Besucher kaufen im Hofladen (Verarbeitungsprodukte) und hinterlassen
  Bewertungen und Kommentare
- Ruf-Wert (0–100) steigert langfristig Besucher und Preise

#### 4.4 Laufende Kosten
- Wasser (Regentonne/Zisterne senken Kosten), Strom (Beleuchtung, Pumpen,
  Brunnen; Solar senkt Kosten)
- Saatgut, Dünger (Kompost als kostenlose Alternative), Tierfutter
- Wartung: Holzobjekte verwittern, Teiche verschlammen, Wege verunkrauten;
  ungewartete Objekte senken Ästhetik
- Optionale Helfer mit Wochenlohn (Gießhilfe, Kassierer am Öffnungstag)

#### 4.5 Finanzübersicht
- Kontostand jederzeit sichtbar, Buchungsliste (Einnahmen/Ausgaben je Kategorie)
- Monats- und Jahresbilanz mit Diagrammen (Einnahmen, Ausgaben, Gewinn)
- Kredit bei der Gartenbank möglich (mit Zinsen, begrenzt)
- Warnung bei drohendem Minus durch Flora oder Rosa

#### 4.6 Fortschritt
- Level und Erfahrungspunkte schalten Pflanzen, Objekte, Rezepte frei
- Gartenbewertung (0–5 Sterne) aus Ertrag, Ästhetik, Biodiversität und Gemütlichkeit
- Gartenwert steigt mit dem Ausbau und beeinflusst Bewertung und Besucherzahl
- Preisgelder bei Gartenschauen
- Balancing: Ein reiner Nutzgarten und ein reiner Schaugarten sollen beide
  profitabel sein, die Kombination am stärksten

## Technik
- Rezepte, Marktpreise, Saisonfaktoren und Marktereignisse als JSON-Dateien
  in game/data/ (ohne Codeänderung erweiterbar)
- Wirtschaftslogik als eigenes, testbares Modul in game/scripts/economy/ (GDScript, Autoload EconomyManager)
- Spielstand-Migration: alte Spielstände erhalten Startwerte für Ruf, Lager
  und Buchungen

## Vorgehen
1. Datenmodell (Produkt, Rezept, Station, Buchung, Marktpreis, Ruf)
2. Wochenmarkt mit dynamischen Preisen und Lager
3. Verarbeitungsstationen und Rezepte
4. Gartenbesuche, Hofladen und Ruf
5. Laufende Kosten und Wartung
6. Finanzübersicht mit Bilanz-Diagrammen
7. Balancing und Hinweise von Flora und Rosa

Liefere vollständigen, lauffähigen Code ohne Platzhalter und beschreibe kurz
die geänderten Dateien.
```
