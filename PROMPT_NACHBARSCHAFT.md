# hAI.BeetSchwestern – Erweiterungsprompt: Nachbarschaft, Café & Events

Optionaler Zusatz zu [`PROMPT.md`](PROMPT.md), umsetzbar in **einer Ausbaustufe**. Setzt [`PROMPT_WIRTSCHAFT.md`](PROMPT_WIRTSCHAFT.md) voraus (Geld, Ruf, Hofladen).

```text
Erweitere das bestehende Spiel „hAI.BeetSchwestern“ in einer Ausbaustufe um
Nachbarschaft, Gartencafé und Events. Bestehende Funktionen, Daten und
Spielstände bleiben unverändert und kompatibel. Halte den Umfang bewusst
schlank, aber vollständig spielbar.

## Inhalt der Ausbaustufe
1. Nachbarschaft
   - 5 Nachbar-NPCs mit Name, Persönlichkeit, Lieblingspflanze und Wunschliste:
     Herr Krause (grummeliger Rentner), Frau Öztürk (Imkerin), Mia (Kind,
     liebt Käfer), Jonas (Koch), Frau Weber (Vorsitzende des Gartenvereins)
   - Beziehung 0–5 Herzen durch Gespräche, Geschenke und erfüllte Wünsche
   - Bei 3 Herzen: Tausch von Saatgut/Produkten; bei 5 Herzen: einmalige
     Belohnung (seltenes Objekt oder Saatgut)
   - Dorf-Pinnwand mit 1–3 wechselnden Bestellungen pro Woche
2. Gartencafé
   - Ein baubares Café (Theke, Tische, Sonnenschirm), ohne Ausbaustufen
   - Speisekarte mit 6 Rezepten aus eigener Ernte (z. B. Erdbeerkuchen,
     Limonade, Kräutertee, Salat, Kürbissuppe, Apfelsaft)
   - Gäste kommen an Öffnungstagen; Trinkgeld steigt mit Gartenbewertung
   - Einnahmen fließen in die bestehende Finanzübersicht
3. Events
   - 4 Jahreszeiten-Events, je einmal im Jahr: Frühlingsfest, Grillabend
     (Sommer), Kürbisfest (Herbst), Lichterabend (Winter)
   - Jedes Event hat 3–4 Anforderungen (z. B. Sitzplätze, Beleuchtung,
     bestimmte Pflanzen, Café geöffnet)
   - Rosa bewertet die Deko, Flora das Essen; Ergebnis 1–3 Sterne mit
     Geld- und Ruf-Belohnung

## Bewusst nicht Teil dieser Ausbaustufe
Neue Grundstücke, Entwicklungsstufen, Personal, Café-Ausbau, private
Events (z. B. Hochzeiten) und NPC-Tagesabläufe – nur so vorbereiten,
dass sie später ergänzt werden können.

## Technik
- Skripte in game/scripts/neighbors/ (GDScript; Nachbarn, Café, Events)
- Daten als JSON in game/data/neighbors/: nachbarn.json, dialoge.json,
  cafe-rezepte.json, events.json – ohne Codeänderung erweiterbar
- Spielstand-Migration: alte Spielstände starten mit 0 Herzen und
  freigeschaltetem Café-Bauplan
- README um Abschnitt „Nachbarschaft, Café & Events“ ergänzen

## Vorgehen
1. Datenmodell und JSON-Dateien
2. Nachbarn mit Dialogen, Herzen und Pinnwand
3. Gartencafé mit Rezepten und Gästen
4. Jahreszeiten-Events mit Bewertung
5. Balancing, Migration, Test

Liefere vollständigen, lauffähigen Code ohne Platzhalter und beschreibe kurz
die geänderten Dateien.
```
