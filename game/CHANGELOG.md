# Changelog

Alle nennenswerten Änderungen an **BeetSchwestern: Mein Traumgarten** werden in dieser Datei dokumentiert.

## [1.1.0] - Mehrspieler Stufe 1

Asynchrone Mehrspieler-Funktionen ohne personenbezogene Daten, vollständig offline-fähig.

### Neu hinzugefügt
- **SaveStore (`scripts/save_store.gd`)**: Universeller Speicher-Wrapper, der `PillowfortStorage` nutzt (falls verfügbar) und im selbst gehosteten Browser-/Desktop-Betrieb automatisch dauerhaft auf `user://` (IndexedDB) ausweicht.
- **OnlineService (`scripts/online/online_service.gd`)**: Asynchroner `HTTPRequest`/JSON-Client (8 s Zeitlimit, max. 1 Wiederholung), automatische Herkunftserkennung im Web-Export (`/api`) sowie konfigurierbare „Server-Adresse“ in den Einstellungen, automatischer Health-Check beim Start (`GET /api/health`) und sanfter Offline-Modus.
- **Datensparsame Gärtner-Identität**: Frei wählbarer Gärtnername (3–20 Zeichen) beim ersten Online-Start mit Hinweis „Bitte keinen echten Namen verwenden.“; lokales Speichern von `player_id` und `secret` (Header `X-Player-Secret`).
- **Schnappschuss & Garten veröffentlichen**: `GardenSnapshot` (`snapshot_version: 1`) mit PNG-Vorschaubild (max. 512×288, Base64), optionaler täglicher Auto-Aktualisierung und kopierbarem 6-stelligem Gartencode.
- **Gärten entdecken & schreibgeschützte Besuchsszene (`scenes/online/visit_garden.tscn`)**: Stöbern nach *Neu*, *Beliebt*, *Zufällig*, per *Gartencode* oder aus lokalen *Favoriten*; schreibgeschützter 3D-Besuch mit freier Kamera (inkl. Gamepad), Flora/Rosa-Kommentar und Button „Zurück in meinen Garten“.
- **Herzen, Geschenke & Briefkasten**: 1 Herz pro Garten und Tag, Geschenke aus dem eigenen Lager mit 12 vorgegebenen freundlichen Grußnachrichten (`data/online/gift_messages.json`) sowie Briefkasten zum Abholen ins eigene Lager.
- **Bestenliste „Schönste Gärten“ & Favoriten**: Wöchentliche Rangliste nach Herzen und Sternen mit hervorgehobenem eigenem Platz sowie lokale Favoriten-Codes in `SaveStore`.
- **Stufe-2-Vorbereitung**: Saubere Schnittstelle `OnlineRealtimeInterface` für spätere Echtzeit-Besuche per WebSocket vorbereitet.

## [1.0.0] - 2026-12-26

Erste vollständige Release-Version (`v1.0`).

### Enthaltene Funktionen
- **Isometrische 3D-Gartenwelt & Bau-System**: Freie Objektplatzierung mit Raster-Umschaltung, Drehung, Rückgängig/Wiederholen, Geländeformung, Beet-Varianten und integriertem Fotomodus (`F`) mit Fotofiltern.
- **Tiefgreifende Gartensimulation**: Dynamische Simulation von Bodenfeuchte, Nährstoffen, Mischkultur, Wetter, Jahreszeiten (Frühling, Sommer, Herbst, Winter) und Tag-Nacht-Wechsel.
- **Kampagne & Sandbox mit Flora & Rosa**: Geführtes Quest-System mit den BeetSchwestern Flora und Rosa sowie freier Sandbox-Modus, automatische Spielstand-Speicherung (Schema v4 mit Migration für v1–v3).
- **Wirtschaftssystem (`W`)**: Wochenmarkt, Lager mit Haltbarkeit, Verarbeitungsstationen, Gartenbesuche, Hofladen, Finanzübersicht und Gartenbank.
- **Nachbarschaft, Gartencafé & Jahreszeiten-Events (`N`)**: 5 Nachbar-NPCs mit Beziehungssystem (0–5 Herzen), Dorf-Pinnwand, baubares Gartencafé mit 6 Rezepten sowie 4 jährliche Feste (Frühlingsfest, Grillabend, Kürbisfest, Lichterabend).
- **Lebendige Gartenbewohner & Audio**: Freilaufender Gartenhund, Singvögel sowie datengetriebenes Audio- und Musiksystem mit Einstellungsmenü.
- **Stylized-Low-Poly-Render-Pipeline**: Prozedurales Terrain-Splatting, Shader-Gras, atmosphärische Beleuchtung, Post-FX, zentrale Jahreszeiten-Farbpalette (`data/palette.json`), modulare Modellzuordnung (`data/models.json`) und wählbare Grafikqualitätsstufen (Niedrig, Mittel, Hoch, Ultra).
