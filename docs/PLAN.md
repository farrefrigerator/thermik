# Technischer Umsetzungsplan und Projektstruktur

## Entscheidungen

* **Godot 4.7, GDScript, Forward+ (Metal auf Apple Silicon).** Keine externen Assets: Modelle aus Grundformen, Texturen prozedural im Shader, Töne synthetisch.
* **Physik getrennt von der Darstellung.** Flugmodell, Polare, Wetter, Thermik und KI sind `RefCounted`-Klassen ohne Szenenbezug. Sie laufen genauso in den Tests und in der grafiklosen Rennsimulation.
* **Feste Physikrate 120 Hz** mit Unterschritten im Flugmodell; Darstellung per Physik-Interpolation.
* **Eine Szene, alles im Code aufgebaut.** `scenes/main.tscn` enthält nur den Hauptknoten. Das hält das Projekt ohne Editor bearbeitbar und prüfbar.
* **Gleiche Regeln für alle.** Spieler und KI teilen Flugmodell, Luftbewegung und Wertung. Die KI steuert über einen Autopiloten mit den normalen Rudern.
* **Welt deterministisch aus einem Startwert** (48 × 48 km, 120-m-Raster), damit man die Landschaft kennenlernen kann.

## Projektstruktur

```
project.godot            Projekteinstellungen (120 Hz Physik, Interpolation, Autoload Settings)
scenes/main.tscn         Hauptszene (nur Wurzelknoten mit main.gd)
shaders/                 Gelände (Feldermuster) und Wolken
scripts/
  core/                  settings.gd (Tastenbelegung, Optionen), mesh_kit.gd (Grundformen)
  physics/               atmosphere.gd, glider_params.gd, flight_model.gd, polar.gd
  weather/               weather.gd, thermal.gd, thermal_field.gd (Thermik, Hang, Turbulenz)
  world/                 terrain.gd (Höhenfeld, Flugplätze, Landmarken), world_builder.gd,
                         sky.gd (Himmel, Sonne, Dunst), cloud_layer.gd (Wolken, Vögel, Thermikhilfe)
  aircraft/              glider.gd (Flugzeug in der Welt), glider_visual.gd (Modell, Ruder),
                         player_controller.gd (Tastatur/Maus)
  ai/                    autopilot.gd (Regelung), ai_pilot.gd (Taktik, Charaktere)
  camera/                camera_rig.gd (Verfolger, Cockpit, frei)
  ui/                    hud.gd (Instrumente), map_view.gd (Karte), menu.gd (Menüs, Tasten)
  audio/                 vario_audio.gd (Variometerton, Fahrtgeräusch)
  game/                  main.gd (Ablauf), task.gd (Aufgaben), race_manager.gd (Wertung),
                         flight_recorder.gd (Flugspur, IGC-ähnlich), records.gd (Bestwerte)
tests/run_tests.gd       automatische Tests (headless)
tools/                   sim_race.gd (Rennsimulation), make_launcher.sh (Mac-Starter), Debug-Skripte
docs/                    dieses Dokument, FLUGPHYSIK.md
```

## Phasen und Stand

| Phase | Inhalt | Stand |
|---|---|---|
| 1 Grundgerüst | Projekt, Gelände, Himmel, Wolken, Modell, Verfolger- und Cockpitkamera, Steuerung | fertig |
| 2 Flugphysik | Auftrieb, Widerstand, Gewicht, Momente, Kurvenflug, Polare, Stabilität, Strömungsabriss | fertig, getestet |
| 3 Konfiguration | Quer-, Höhen-, Seitenruder, Wölbklappen (6 Stufen), Bremsklappen, Trimmung, Animation | fertig, getestet |
| 4 Thermik und Wetter | Thermiksäulen mit Lebenszyklus, Wolken, Wind, Drift, Hangaufwind, TE-Variometer, Ton | fertig, getestet |
| 5 Streckenflug | Große Welt, Karte, Wendepunkte, freier Flug, Flugaufzeichnung | fertig |
| 6 KI | Thermiksuche, Kreisen mit Zentrieren, Sollfahrt, Klappen, Landung, vier Charaktere | fertig, per Simulation geprüft |
| 7 Wettbewerb | Startlinie mit Startfenster, Wendezylinder, Ziellinie, Zeit, Rangliste, Bestzeiten | fertig |
| 8 Feinschliff | Ton, Einstellungsmenü mit freier Tastenbelegung, Tageszeit, Mac-Starter | fertig; Export als eigenständige .app braucht die Godot-Export-Templates |

## Mögliche Erweiterungen

Ghost gegen die eigene Bestzeit (die Flugspur wird bereits aufgezeichnet), Wiederholung eines Fluges, Windenstart und F-Schlepp, Kollisionen zwischen Flugzeugen, Wolkenschatten, Joystick-Unterstützung, weitere Flugzeugtypen (neue `GliderParams`-Funktion genügt).
