# Credits & Asset-Lizenzen (BeetSchwestern: Mein Traumgarten)

## 1. Enthaltene 3D-Modelle & Prozedurale Assets
- Alle derzeit enthaltenen `.glb`-Modelle unter `assets/models/` sowie die prozeduralen Fallback-Geometrien (`scripts/render/assets/procedural_model_factory.gd`), Shader (`scripts/render/shaders/`) und die Farbpalette (`data/palette.json`) sind Eigenentwicklungen für **BeetSchwestern: Mein Traumgarten** unter **CC0 1.0 Universal (Public Domain)**.

## 2. Empfohlene optionale CC0-Asset-Packs zum Erweitern / Austauschen
Das Spiel liest alle 3D-Zuordnungen aus `data/models.json`. Du kannst jederzeit eigene oder freie CC0-glTF/GLB-Modelle in `assets/models/` ablegen und in `data/models.json` referenzieren (mit `datei`, `skalierung`, `rotation`, `varianten` und `lod`). Fehlt eine Datei, greift automatisch der weiche prozedurale Stylized-Low-Poly-Fallback.

| Asset-Pack | Autor | Lizenz | Verwendung | Zielordner |
|---|---|---|---|---|
| **Nature Kit** | Kenney (kenney.nl) | CC0 1.0 | Bäume, Büsche, Steine, Zäune, Blumen, Wege | `assets/models/kenney_nature/` |
| **Furniture Kit** | Kenney (kenney.nl) | CC0 1.0 | Bänke, Tische, Stühle, Gartencafé-Möbel | `assets/models/kenney_furniture/` |
| **Food Kit** | Kenney (kenney.nl) | CC0 1.0 | Gemüse, Obst, Kuchen, Gläser für Marktstand & Café | `assets/models/kenney_food/` |
| **Ultimate Nature Pack** | Quaternius (quaternius.com) | CC0 1.0 | Organische Bäume, Sträucher, Gräser, Felsen | `assets/models/quaternius_nature/` |
| **Stylized Nature MegaKit** | Quaternius (quaternius.com) | CC0 1.0 | Stilisierte Blumen, Bäume, Hecken, Deko | `assets/models/quaternius_stylized/` |
| **Poly Pizza (CC0-Filter)** | Diverse (poly.pizza) | CC0 1.0 | Einzelobjekte (Gießkanne, Laterne, Pavillon, Teich) | `assets/models/poly_pizza/` |
| **HDRI-Umgebungslicht** | Poly Haven (polyhaven.com) | CC0 1.0 | Optionale `.hdr`/`.exr`-Skyboxes für `WorldEnvironment` | `assets/hdri/` |

## 3. Schriftarten
- **Lilita One**, **Varela Round**, **Noto Sans**, **Noto Sans Symbols 2**, **Noto Emoji**: SIL Open Font License (OFL), siehe `assets/fonts/OFL.txt`.
