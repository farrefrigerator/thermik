# NRW-Karte bauen

Die fertigen Kartendaten liegen in `data/nrw/` (rund 19 MB) und werden vom Spiel geladen. Neu bauen muss man sie nur, wenn sich an der Karte etwas ändern soll (Kammhöhe, Wahrzeichen, neuere OSM-Daten).

1. Ordner anlegen, darin:
   * `nrw.osm.pbf` und `nds.osm.pbf` von <https://download.geofabrik.de/europe/germany/> (`nordrhein-westfalen-latest`, `niedersachsen-latest`), zusammen rund 1,4 GB
   * `dem/` mit den 15 Kacheln `Copernicus_DSM_COG_10_N50..52_00_E005..009_00_DEM.tif` aus dem Bucket `copernicus-dem-30m` (AWS, Region eu-central-1), zusammen rund 400 MB
2. `brew install osmium-tool`, dann `tools/map/1_osm.sh <Ordner>` (etwa eine Minute)
3. Eigene Python-Umgebung, damit die numpy-Version des Systems unberührt bleibt:
   `python3 -m venv ~/geovenv && ~/geovenv/bin/pip install rasterio pillow scipy`
4. `~/geovenv/bin/python tools/map/2_build.py <Ordner> data/nrw` (etwa 20 Sekunden)

5. `~/geovenv/bin/python tools/map/3_places.py <Ordner> data/nrw` (etwa 15 Sekunden): Wegpunkte (`places.bin`) und einzelne Bauwerke (`objects.bin`). Braucht zusätzlich `edly.cup` im Ordner: <https://soaringweb.org/TP/Borken_Hoxfeld> (SeeYou-Datei der Platzmeisterschaft EDLY 2026). Immer nach Schritt 4 laufen lassen. `MIN_AREA` legt fest, ab welcher Grundfläche ein Gebäude einzeln gezeichnet wird.

6. `python3 -I tools/map/4_airspace.py <DE-ASP-National-DFS.txt> data/nrw`: Lufträume (`airspace.json`) aus <http://download.xcsoar.org/content/airspace/country/DE-ASP-National-DFS.txt> (DFS, CC BY 4.0). Unabhängig von den anderen Schritten, zum Auffrischen genügt die neue Datei. `test_airspace_data` prüft Lage und Zeiten.

7. `~/geovenv/bin/python tools/map/5_power.py <Ordner> data/nrw`: Freileitungen ab 110 kV (`power.bin`) aus `power.geojsonl` (legt Schritt 2 an). Jeder Punkt ist ein echter Maststandort; rund um Flugplätze bleiben die Leitungen weg.

Stellschrauben oben in `2_build.py`: `KAMM` (Stützpunkte des Teutoburger Waldes), `KAMM_MIN`/`KAMM_MAX` (Höhe), `FUSS_LUV`/`FUSS_LEE` (Flankenbreite), `KRAFTWERKE`, `WAHRZEICHEN`.

Dateien: `height.bin` (Höhen, 125 m), `cover.bin` (Wald, Siedlung, Wasser, Industrie; 62,5 m), `lines.bin` (Straßen, Bahnen, Flüsse je 8-km-Kachel), `tracks.bin` (durchgehende Bahnen für den Verkehr), `wind.bin` (Windräder), `map.bin` (Kartenbild, WebP), `meta.json` (Flugplätze, Orte, Gipfel, Seen, Wahrzeichen, Kammlinie, Landesgrenze).

Quellen: © OpenStreetMap-Mitwirkende (Open Database License 1.0), Copernicus DEM GLO-30 © DLR e.V. 2010-2014 und © Airbus Defence and Space GmbH 2014-2018, bereitgestellt durch die Europäische Union und die ESA. Die Angabe steht im Hauptmenü und muss bei Weitergabe erhalten bleiben.
