# Arbeiten mit Git

Das Projekt liegt auf GitHub: <https://github.com/farrefrigerator/thermik> (öffentlich).

## Was hineingehört

| Ordner | Größe | ins Repository |
|---|---|---|
| `scripts`, `scenes`, `shaders`, `tests`, `tools`, `docs` | rund 2 MB | ja |
| `data/nrw` | 20 MB | ja, größte Datei `height.bin` mit 7 MB |
| `.godot` | klein | nein, legt Godot neu an |
| `build` (Sicherungen) | 20 MB | nein |
| `dist` (fertige Spiele) | rund 380 MB | nein, als Release-Anhang |

Git LFS ist nicht nötig: GitHub warnt erst ab 50 MB je Datei und sperrt ab 100 MB. Sinnvoll würde es erst, wenn die Kartendaten oft neu gebaut werden, denn jede Fassung bleibt für immer in der Geschichte.

Die Dateien `*.uid` und `*.import` gehören dazu. Godot findet darüber seine Skripte und Bilder wieder.

## Auf einem neuen Rechner

```bash
git clone https://github.com/farrefrigerator/thermik.git
cd thermik
godot --headless --path . --import     # einmalig, legt .godot an
./run.sh
```

## Offen, weil das Repository öffentlich ist

* Eine Lizenz für den eigenen Code fehlt noch (Datei `LICENSE`).
* Kartendaten: OpenStreetMap (ODbL) verlangt die Namensnennung und dass Datenbanken daraus unter derselben Lizenz stehen. Copernicus DEM und DFS (CC BY 4.0) verlangen die Quellenangabe. Alle Angaben stehen im Hauptmenü und in `tools/map/README.md`.
* Die Wendepunkte der Platzmeisterschaft stammen von soaringweb.org, eine Lizenz ist dort nicht angegeben.

## Danach im Alltag

* Vor einer größeren Änderung: `git switch -c name-der-aenderung`, danach `tests/run_all.sh` und `tests/play.sh`.
* Fertiges Spiel: `tools/build_all.sh --zip`, dann `gh release create v1.0 dist/Thermik.zip`.
* Die Commit-Adresse ist nur für dieses Projekt auf die GitHub-Noreply-Adresse gestellt, damit keine E-Mail-Adresse veröffentlicht wird. Auf einem neuen Rechner bitte ebenso einstellen (`git config user.email`).
