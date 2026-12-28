# hAI.BeetSchwestern – Erweiterungsprompt: Mehrspieler Stufe 1 (asynchron)

Optionaler Zusatz für **Pillowfort**. Pillowfort setzt nur den **Spiel-Client in Godot** um. Der Server (`server/`, zweiter Container im Portainer-Stack) wird separat im Repo gebaut und hält sich an die unten festgelegte API.

```text
Erweitere das bestehende Godot-Spiel „BeetSchwestern: Mein Traumgarten“
(Godot 4.5, GDScript, Renderer gl_compatibility, Web-Export) um asynchrone
Mehrspieler-Funktionen: Gärten anderer besuchen, liken, Geschenke
hinterlassen, Gärten per Code teilen und eine Bestenliste.

## Feste Rahmenbedingungen – unbedingt einhalten
- Nur GDScript im bestehenden Projekt ändern bzw. ergänzen. Keine neuen
  Engines, keine C#-Skripte, keine GDExtensions, keine Addons mit
  nativen Bibliotheken.
- Die Autoloads PillowfortGamepad, PillowfortStorage, GameData und
  AudioManager sowie der Ordner res://pillowfort/ bleiben unverändert.
- Bestehende Funktionen, Spielstände (Schlüssel „garden_save_v1“),
  Benutzeroberfläche und Design bleiben unverändert. Neue Fenster
  übernehmen exakt den vorhandenen Stil (bestehendes Theme und Schriften).
- Das Spiel muss ohne Server vollständig spielbar bleiben. Ist kein
  Server erreichbar, werden die Mehrspieler-Menüpunkte ausgegraut mit dem
  Hinweis „Online-Funktionen sind gerade nicht erreichbar.“ – keine
  Fehlermeldungen, kein Absturz, kein Hängen.
- Keine Geheimnisse, Tokens oder Server-Adressen fest im Code.

## Speichern auch außerhalb von Pillowfort
- Wenn die Pillowfort-Bridge nicht verfügbar ist (Spiel läuft selbst
  gehostet im Browser), sollen Spielstand und Einstellungen trotzdem
  dauerhaft erhalten bleiben: Wrapper-Skript res://scripts/save_store.gd
  (Autoload „SaveStore“) nutzt PillowfortStorage, falls verfügbar,
  sonst user:// (im Browser IndexedDB). Alle bestehenden Aufrufe von
  PillowfortStorage auf SaveStore umstellen, gleiche Schlüssel und
  gleiches Rückgabeformat { ok, data, error }.

## Server-Verbindung
- Neues Autoload „OnlineService“ (res://scripts/online/online_service.gd)
  mit HTTPRequest, JSON, Zeitlimit 8 Sekunden, Wiederholung höchstens 1×.
- Server-Adresse:
  1. Im Web-Export: gleiche Herkunft wie das Spiel (window.location.origin
     über JavaScriptBridge), Pfad /api
  2. Sonst bzw. zusätzlich: Feld „Server-Adresse“ in den Einstellungen,
     gespeichert über SaveStore unter „online_settings“
- Beim Start GET /api/health; nur bei Erfolg Online-Funktionen aktivieren.

## Spieler-Identität (ohne personenbezogene Daten)
- Kein Konto, keine E-Mail, kein Klarname.
- Beim ersten Online-Start: frei wählbarer Gärtnername (3–20 Zeichen,
  Buchstaben, Zahlen, Leerzeichen, - und _), dazu zeigt das Spiel den
  Hinweis „Bitte keinen echten Namen verwenden.“
- POST /api/players liefert player_id und secret; beides lokal über
  SaveStore unter „online_identity“ speichern; secret nie anzeigen,
  bei jeder schreibenden Anfrage als Header X-Player-Secret mitsenden.

## Funktionen
1. Garten veröffentlichen
   - Button „Garten veröffentlichen“: sendet einen Schnappschuss
     (Gartendaten als JSON, Gartenname, Stil, Sterne, Vorschaubild als
     PNG max. 512×288, Base64) an PUT /api/gardens/me
   - Optional automatisch einmal pro Spieltag aktualisieren
   - Gartencode (6 Zeichen, z. B. „ROSE42“) anzeigen und kopierbar machen
2. Gärten besuchen
   - Fenster „Gärten entdecken“ mit Reitern: Neu, Beliebt, Zufällig,
     Code eingeben
   - Besuch lädt den Schnappschuss schreibgeschützt in eine eigene
     Besuchsszene (gleiche Darstellung wie der eigene Garten, Kamera frei,
     kein Bauen, keine Simulation); Button „Zurück in meinen Garten“
   - Flora oder Rosa kommentieren den besuchten Garten kurz
3. Liken und Geschenke
   - Pro Garten 1 Herz pro Spieler und Tag (POST /api/gardens/{code}/like)
   - Geschenk hinterlassen: ein Saatgut oder Produkt aus dem eigenen Lager
     plus eine kurze Nachricht aus 12 vorgegebenen, freundlichen Sätzen
     (kein Freitext, damit keine Moderation nötig ist)
     (POST /api/gardens/{code}/gifts)
   - Erhaltene Geschenke beim nächsten Start im Briefkasten abholen
     (GET /api/gifts, POST /api/gifts/{id}/claim); Gegenstände ins Lager
4. Bestenliste
   - Wöchentliche Liste „Schönste Gärten“ nach Herzen und Sternen
     (GET /api/leaderboard?period=week)
   - Eigener Platz hervorgehoben
5. Freundesliste (lokal)
   - Besuchte Gärten als Favoriten speichern (nur Codes, lokal in SaveStore)

## Server-API (bereits festgelegt, nicht selbst implementieren)
Alle Antworten JSON: { "ok": true, "data": ... } bzw.
{ "ok": false, "error": "<code>" }
- GET  /api/health → { version }
- POST /api/players { name } → { player_id, secret }
- PUT  /api/gardens/me { name, style, stars, snapshot, preview_png_base64 }
  → { code }
- GET  /api/gardens?sort=new|popular|random&limit=20
  → [ { code, name, owner_name, style, stars, likes, preview_url } ]
- GET  /api/gardens/{code} → { code, name, owner_name, style, stars,
  likes, snapshot, updated_at }
- POST /api/gardens/{code}/like → { likes }
- POST /api/gardens/{code}/gifts { item_id, amount, message_id } → { gift_id }
- GET  /api/gifts → [ { gift_id, from_name, item_id, amount, message_id,
  created_at } ]
- POST /api/gifts/{gift_id}/claim → { item_id, amount }
- GET  /api/leaderboard?period=week → [ { rank, code, name, owner_name,
  likes, stars } ]
Fehlercodes: not_found, rate_limited, invalid_input, unauthorized,
server_error – jeweils mit freundlicher deutscher Meldung im Spiel.

## Daten im Spiel
- Die 12 Geschenk-Nachrichten als res://data/online/gift_messages.json
  (message_id, text)
- Schnappschuss-Format als Funktion export_snapshot()/import_snapshot()
  in einem eigenen Skript, Version im Feld „snapshot_version“: 1

## Technik
- Neue Skripte unter res://scripts/online/, neue Szenen unter
  res://scenes/online/
- Netzwerk nur über HTTPRequest (kein ENet, kein WebRTC in Stufe 1)
- Alle Anfragen asynchron mit await, UI bleibt bedienbar, Ladeanzeige im
  vorhandenen Stil
- Steuerung auch per Gamepad über die vorhandene Pillowfort-Gamepad-Logik
- Für spätere Stufe 2 (Echtzeit-Besuch per WebSocket) Schnittstellen
  vorbereiten, aber nicht umsetzen
- CHANGELOG.md und game/README.md um „Mehrspieler Stufe 1“ ergänzen

## Vorgehen
1. SaveStore-Autoload und Umstellung der bestehenden Speicheraufrufe
2. OnlineService mit Health-Check und Server-Adresse
3. Gärtnername und Identität
4. Schnappschuss-Export/-Import und Veröffentlichen
5. Fenster „Gärten entdecken“ und Besuchsszene
6. Herzen, Geschenke, Briefkasten
7. Bestenliste und Favoriten
8. Offline-Verhalten und Fehlermeldungen testen

Liefere vollständigen, lauffähigen GDScript-Code ohne Platzhalter und
beschreibe kurz die geänderten Dateien.
```

## Ausblick Stufe 2 (später, eigener Prompt)
Echtzeit-Besuch per WebSocket: Besucher:innen laufen gleichzeitig durch den Garten, sehen sich gegenseitig, nutzen Emotes aus einer festen Liste. Bauen bleibt dem Besitzer vorbehalten.
