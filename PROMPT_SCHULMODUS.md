# hAI.BeetSchwestern – Erweiterungsprompt: Schulmodus

Optionaler Zusatz zu [`PROMPT.md`](PROMPT.md). Abschnitte können einzeln umgesetzt werden.

```text
Erweitere das bestehende Spiel „hAI.BeetSchwestern“ um einen Schulmodus für
den Einsatz im Unterricht der Sekundarstufe I (Realschule, Baden-Württemberg).
Bestehende Funktionen, Daten und Spielstände bleiben unverändert und kompatibel.

## Ziel
Lehrkräfte können das Spiel im Unterricht gezielt einsetzen: Aufträge
vergeben, Lernfortschritt sehen und Ergebnisse besprechen. Fachliche Bezüge:
BNT (Klasse 5/6), Biologie, Technik, WBS (Wirtschaft), Medienbildung und
Leitperspektive Bildung für nachhaltige Entwicklung (BNE).

## 1. Lehrkraft-Bereich
- Eigener, passwortgeschützter Bereich (Passwort per Umgebungsvariable,
  nicht im Code)
- Klassen anlegen (z. B. „7b Technik“); pro Klasse ein Beitrittscode
- Schüler:innen treten nur mit Code und frei wählbarem Spitznamen bei –
  keine Klarnamen, keine E-Mail, keine personenbezogenen Daten (DSGVO)
- Lehrkraft-Dashboard: Liste der Spitznamen, Auftragsstatus, Sternebewertung,
  Garten-Vorschaubild, letzte Aktivität
- Spiel für die Klasse pausieren/freigeben (z. B. für Besprechungsphasen)
- Klassen und Daten mit einem Klick löschen

## 2. Unterrichts-Aufträge
- Auftragsbibliothek mit fertigen Aufträgen je Fach und Thema, z. B.
  - BNT/Biologie: „Lege ein Beet mit Mischkultur an“, „Schaffe Lebensraum
    für 5 Nützlinge“, „Ordne Pflanzen nach Licht- und Wasserbedarf“
  - Technik: „Plane ein Bewässerungssystem mit Regentonne“, „Baue ein
    Gewächshaus und vergleiche den Ertrag“, „Plane eine Solarbeleuchtung“
  - WBS: „Erziele 500 Taler Gewinn in einer Saison“, „Vergleiche Verkauf
    frisch vs. verarbeitet“, „Lies die Jahresbilanz und erkläre den Verlust“
  - BNE: „Senke Wasser- und Stromkosten um 30 %“, „Erreiche Biodiversität 80“
- Jeder Auftrag hat: Fach, Klassenstufe (5–10), Dauer (z. B. 20 Minuten),
  Lernziel in einfacher Sprache, Erfolgsbedingungen, Hilfestufen
- Eigene Aufträge per Formular erstellen (ohne Programmierung), als JSON
  exportieren/importieren und mit Kolleg:innen teilen
- Aufträge in game/data/school/assignments/

## 3. Lernmodus für Schüler:innen
- Kein Zeitdruck: Zeit läuft nur bei Aktionen oder in gewählter Geschwindigkeit
- Kein „Verlieren“: kein Bankrott, kein Absterben ohne Warnung und Hilfe
- Flora und Rosa geben gestufte Hilfen (Tipp 1 → Tipp 2 → Lösungsweg)
- Beobachtungsfragen im Spiel („Warum wächst die Tomate im Schatten schlechter?“),
  Antwort wird im Heft notiert – das Spiel zeigt dafür einen klaren
  „Heft-Hinweis“ mit Merksatz in vollständigen Sätzen
- Differenzierung: drei Niveaus (Basis, Standard, Experte) je Auftrag
- Barrierearm: große Schrift, Vorlesefunktion (Web Speech API), hoher
  Kontrast, einfache Sprache, Bedienung komplett per Tastatur möglich

## 4. Ergebnisse & Besprechung
- Ergebnisansicht je Auftrag: erreichte Bedingungen, Kennzahlen (Ertrag,
  Kosten, Biodiversität, Wasserverbrauch), Screenshot des Gartens
- Präsentationsmodus für den Beamer: Gärten der Klasse nebeneinander
  vergleichen (anonym nach Spitznamen), gemeinsame Besprechung
- Export als PDF/CSV (nur Spitznamen und Kennzahlen) für die Lehrkraft
- Reflexionskarte am Ende: „Was hat gut funktioniert? Was würdest du ändern?“

## 5. Unterrichtsbetrieb
- Läuft komplett im Schul-LAN ohne Internet (alle Assets lokal)
- Funktioniert auf Schulrechnern und Tablets, auch bei schwacher Hardware
  (Grafikstufe „niedrig“ automatisch)
- Ruhemodus für Sound standardmäßig aktiv
- Kurzanleitung für Lehrkräfte als Seite im Spiel und als docs/LEHRKRAFT.md
  (Einrichtung, Klasse anlegen, Auftrag vergeben, Ergebnisse besprechen)

## Technik
- Backend-Erweiterung (Express + SQLite): Klassen, Beitrittscodes,
  Spitznamen, Auftragsfortschritt; Daten unter /data
- Neue Umgebungsvariablen: TEACHER_PASSWORD, SCHOOL_MODE=true|false
  (in .env.example dokumentieren)
- Neue Module: game/client/src/school/, game/server/school/
- Kein Tracking, keine externen Dienste, keine Cookies außer Sitzung
- README um Abschnitt „Schulmodus“ ergänzen

## Vorgehen
1. Datenmodell (Klasse, Code, Teilnehmer:in, Auftrag, Ergebnis)
2. Lehrkraft-Bereich und Beitritt per Code
3. Auftragsbibliothek und Auftragseditor
4. Lernmodus mit Hilfestufen, Heft-Hinweisen und Differenzierung
5. Ergebnisansicht, Präsentationsmodus, Export
6. Barrierefreiheit, Offline-Betrieb, Lehrkraft-Anleitung

Liefere vollständigen, lauffähigen Code ohne Platzhalter und beschreibe kurz
die geänderten Dateien.
```
