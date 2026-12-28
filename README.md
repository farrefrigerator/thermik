# Thermik: Segelflug-Streckensimulator für macOS und Windows

Ein minimalistischer 3D-Segelflugsimulator: Thermik finden, sauber auskurbeln, Höhe machen und effizient zur nächsten Wolke gleiten. Im freien Streckenflug oder im Rennen gegen KI-Piloten mit unterschiedlichen Flugstilen.

| Am Teutoburger Wald | Im Cockpit über Köln |
|---|---|
| ![Hangflug](docs/bilder/hang.jpg) | ![Cockpit](docs/bilder/cockpit.jpg) |

## Aufbau des Projekts

| Ordner | Inhalt |
|---|---|
| `scenes`, `scripts` | das Spiel: `aircraft` (Flugzeuge), `physics` (Flugmodell), `weather`, `world` (Karte, Lufträume, Leitungen), `ai`, `game` (Ablauf, Wertung, Funk, Wiederholung), `ui`, `net` |
| `shaders` | Gelände, Wolken, Bäume, Regen |
| `data/nrw` | fertige Kartendaten, gebaut mit `tools/map` |
| `tests` | automatische Prüfungen (`run_all.sh`, `play.sh`) |
| `tools` | Spielordner bauen, Karte bauen, Rennen simulieren |
| `docs` | [Flugphysik](docs/FLUGPHYSIK.md), [Plan](docs/PLAN.md), [Ideen](docs/IDEEN.md), [Arbeiten mit Git](docs/GIT.md), [ursprünglicher Auftrag](docs/PROJEKTAUFTRAG.md) |

Kartendaten © OpenStreetMap-Mitwirkende (ODbL), Höhen Copernicus DEM © DLR e.V. / Airbus, Lufträume © DFS (CC BY 4.0), Wendepunkte Worldwide Soaring Turnpoint Exchange. Einzelheiten in [tools/map/README.md](tools/map/README.md). **Nicht für echte Flüge verwenden.**

## Installation

1. Godot 4 installieren (einmalig):
   ```
   brew install --cask godot
   ```
   Getestet mit Godot 4.8 auf macOS 27 (Apple Silicon).
2. Fertig. Es gibt keine weiteren Abhängigkeiten, das Spiel braucht kein Internet.

## Starten

Eine der drei Möglichkeiten:

* **Doppelklick auf `build/Thermik.app`** (Starter, der das Projekt mit dem installierten Godot öffnet). Neu erzeugen mit `./tools/make_launcher.sh`, falls der Projektordner verschoben wurde.
* Im Terminal: `./run.sh`
* In Godot: Projekt importieren (`project.godot`) und mit F5 starten.

Beim ersten Start erzeugt Godot den Ordner `.godot/` (Import-Cache); das dauert einige Sekunden.

### Spielordner für Windows und Mac (ohne Godot)

```
./tools/build_all.sh          # baut dist/Thermik/ (Thermik.exe + Thermik.app)
./tools/build_all.sh --zip    # zusätzlich dist/Thermik.zip
```
Den Ordner `dist/Thermik` auf den anderen Rechner kopieren und starten, es muss nichts installiert werden. Darin liegen außerdem `LIESMICH.txt` (Anleitung für Mitspieler), ein Starter mit einfacher Grafik für ältere Windows-Rechner, eine Firewall-Freigabe für Windows und ein Entsperr-Skript für den Mac.
Benötigt die Godot-Export-Templates; installiert sind nur die für macOS und Windows x86_64 (`~/Library/Application Support/Godot/export_templates/4.8.stable`, 307 MB; nach einem Godot-Update müssen die Templates zur neuen Version passen). Das Skript schreibt den Programmstand nach `version.txt` (Datum plus Prüfsumme der Skripte). Beim Beitreten vergleicht das Spiel diesen Stand, deshalb **nach jeder Codeänderung neu bauen und den Ordner neu verteilen**.

## Steuerung

Alle Tasten sind im Menü unter *Einstellungen und Tastenbelegung* frei änderbar. Im Flug zeigt **R** die aktuelle Belegung, nach Themen geordnet.

| Taste | Funktion |
|---|---|
| W / S | Höhenruder: Nase runter / Nase hoch (Fahrt aufnehmen / langsamer werden). Im Kreis gibt der Kreisflug-Assistent den nötigen Zug selbst dazu (abschaltbar) |
| A / D | Querruder links / rechts |
| Q / E | Seitenruder links / rechts (Seitenruder-Assistent ist standardmäßig an) |
| Pfeil hoch / runter | Wölbklappe Richtung negativ (schnell) / positiv (langsam, Kreisen) |
| B | Bremsklappen: kurz tippen = ganz aus bzw. ganz ein, gedrückt halten = stufenlos ausfahren |
| V | Bremsklappen stufenlos einfahren (halten) |
| F / G | Trimmung vorn / hinten |
| T | **Austrimmen:** hält ab jetzt die gerade geflogene Fahrt, geradeaus und im Kreis. Danach Höhenruder loslassen; die Querlage steuert man weiter selbst |
| Z (deutsche Tastatur) | Navigation: nächsten Flugplatz als Ziel wählen (weiteres Drücken: der übernächste und so weiter) |
| Y (deutsche Tastatur) | Motor ein/aus (nur Eigenstarter) |
| Bild auf / Bild ab | MacCready-Wert erhöhen / verringern |
| C | Kamera wechseln: Verfolger, Cockpit, frei, Zuschauer am Boden |
| 0 | Funk: Menü öffnen, dann sendet die Ziffer den Spruch |
| 9 | Mückenputzer (nur Flugzeuge, die welche haben) |
| Option (Alt) halten + Maus | Umsehen, beim Loslassen zurück zur normalen Sicht |
| Tab | Freie Kamera: nächstes Flugzeug beobachten |
| M | große Karte (genordet). Klick setzt das Ziel, Rechtsklick hängt einen Punkt an die Strecke, Ziehen verschiebt, Mausrad zoomt (Mausrad über dem Streckenflugrechner zoomt dessen Karte). Eingezeichnet sind der Gleitbereich mit Wind und Gelände und die erreichbaren Plätze mit Ankunftshöhe. Die Karte im Streckenflugrechner unten rechts dreht mit: oben ist immer die eigene Flugrichtung, der rote Pfeil zeigt nach Norden |
| N | Namen ein/aus |
| L | Flugspur ein/aus |
| H | Thermik sichtbar machen, nur im freien Streckenflug (Säulen mit Windneigung, Farbe nach Steigen: blau schwach, grün, gelb, rot kräftig; Kern kräftiger als Mantel; dazu Kreise auf der Karte) |
| K | Wasserballast ablassen ein/aus (etwa zwei Minuten für 150 kg) |
| P | Radbremse (halten) |
| I | Kamera auf den nächsten Mitspieler bzw. zurück zu dir |
| . (Punkt) | Doppelsitzer: Steuer übernehmen bzw. übergeben |
| Eingabe | Mehrspieler-Chat |
| 1 | Blase des Piloten: in die Tüte pinkeln, nochmal drücken wirft die Tüte ab |
| U | Fahrwerk ein-/ausfahren (am Boden gesperrt; Warnton, wenn die Bremsklappen draußen sind und das Rad drin ist) |
| O | Ausklinken (Winde, Schlepp); am Heimatplatz stehend: neuer Start |
| X | Zeitraffer 1x / 2x / 4x |
| J | Maussteuerung (Maus = Knüppel, mittlere Maustaste = Knüppel mittig) |
| Leertaste (halten) | In den Himmel schauen: Die Kamera schwenkt in jeder Ansicht nach oben zu den Wolken, beim Loslassen zurück |
| Rücktaste | Pause |
| R | Tastenbelegung ein/aus (auch per Knopf unten) |
| Esc | Menü. Nur dort gibt es „Flugzeug zurücksetzen"; nach einem Bruch oder Zieldurchgang ist der Knopf vorgewählt, dann genügt die Eingabetaste |

Umsehen: Option (Alt) gedrückt halten und die Maus bewegen. Die Sicht dreht sich in jeder Kameraansicht mit; beim Loslassen schwenkt sie zurück zur normalen Sicht. Die Taste lässt sich im Menü umbelegen. Außerdem: rechte oder linke Maustaste gedrückt halten und ziehen dreht die freie Kamera dauerhaft, Mausrad = Abstand.

## Spielmodi

* **Start:** F-Schlepp, Windenstart oder (wie früher) schon ausgeklinkt in der Luft, im Menü wählbar. Am Boden wird wie in echt nacheinander gestartet: eine Startstelle, die Segler stehen daneben aufgereiht und rollen der Reihe nach vor (Winde alle 60 s, Schlepp alle 40 s). Die Aufgabe beginnt erst mit dem Überfliegen der Startlinie. **F-Schlepp:** Das Schleppflugzeug (180 PS) rollt an, bis das 45-m-Seil straff ist, und gibt dann Vollgas. Der Segler hebt zuerst ab und bleibt knapp über der Bahn, bis nach rund 300 m auch der Schlepper fliegt; der holt bodennah Fahrt auf und steigt dann mit einer zum Segler passenden Schleppgeschwindigkeit (etwa das 1,7-fache der Mindestfahrt, rund 120 bis 135 km/h) auf etwa 600 m über Grund. In ruhiger Luft ergibt das 3 bis 4 m/s. Der Schlepper fliegt durch dieselbe Luft wie der Segler: Vor einem Bart hebt er sich zuerst, gut eine Sekunde später trägt es auch den Segler. Also nicht sofort hinterherziehen. Das Seil zieht an beiden: Wer zu hoch fliegt, hebt dem Schlepper das Heck an und bremst ihn. Vor dem Start wird auf Schleppgeschwindigkeit getrimmt; knapp über dem Schlepper fliegen, Taste O klinkt aus, sonst klinkt der Schlepppilot nach 45 s aus (auch wenn der Segler zu hoch oder zu weit seitlich ist). **Windenstart:** steil auf 300 bis 400 m, das Seil klinkt über der Winde selbst aus; wer zu steil zieht, reißt die Sollbruchstelle. Am Boden richtet sich der Segler höchstens bis zum Aufsitzen des Hecks auf. Der **Startassistent** (Einstellungen, in Stufe Realistisch aus) fliegt den Start, bis man selbst den Knüppel bewegt; danach lässt er im Windenstart nur kurz vor dem Abriss den Knüppel etwas nach. Wer vor dem Abflug wieder am Heimatplatz landet, bekommt mit Taste O einen neuen Start (die KI auch). Das Startfenster öffnet zwei Minuten nach dem voraussichtlich letzten Start.
* **Freier Streckenflug:** Start am Heimatplatz (oder schon ausgeklinkt darüber). Flugstrecke, größter Abstand und gefundene Bärte werden aufgezeichnet; der größte Abstand zählt als Rekord.
* **Rennen gegen KI:** Sechs Strecken ab Borken-Hoxfeld über echte Orte (Schnupperstrecke 102 km, Münsterland-Runde 166 km, Rhein und Ruhr 204 km, Zum Teutoburger Wald 239 km, Große NRW-Runde 329 km, Diplom-Strecke 455 km), eine **Gebietsaufgabe** (vier Gebiete mit 14 bis 18 km Radius, Mindestzeit 3:00; gewertet wird der Punkt je Gebiet, der die längste Strecke ergibt, wer früher ankommt, bekommt trotzdem die Mindestzeit angerechnet) und zwei **Hangflugaufgaben** am Teutoburger Wald: die Hangflugstrecke (48 km, dreimal hin und zurück bei Oerlinghausen, Start in Oerlinghausen) und der Teuto-Marathon (183 km, die ganze Kante hin und zurück, Start in Rheine-Eschendorf). Die Hangaufgaben bringen ihr Wetter mit: Im Menü springt das Wetter auf „windig“, und der Wind steht quer auf der Kante. Die Kante ist auf der Karte blau eingezeichnet, die Startlinie liegt auf der Kante, und davor fliegt man am Hang hin und her. Der Hang trägt bis etwa 300 m über den Kamm, am besten knapp vor der Flanke; im Lee dahinter fällt die Luft. Das Startfenster öffnet nach 90 Sekunden (beim Start am Boden später, siehe oben). Abgeflogen wird über die grüne Startlinie, höchstens 250 m unter der aktuellen Basis (die Höchsthöhe steht im HUD); erneutes Abfliegen ist erlaubt. Wendepunkte sind Zylinder mit 500 m Radius, das Ziel ist eine Linie am Heimatflugplatz, die man mindestens 80 m hoch überfliegen muss (sonst nur Streckenpunkte). **Danach muss man landen**, und zwar am Zielflugplatz: Außenlandung nach dem Ziel kostet 100 Punkte, eine Bauchlandung (Fahrwerk vergessen) 50, ein Bruch macht die Zielankunft ungültig. Der Wettbewerbstag endet erst, wenn alle stehen. Rangliste: Zielankünfte nach Geschwindigkeit, alle anderen nach Strecke. Am Ende gibt es Tagespunkte (Sieger 1000, Zielankünfte 400 + 600 nach Geschwindigkeit, sonst bis 400 nach Strecke) und eine Gesamtwertung über mehrere Wettbewerbstage (im Menü zurücksetzbar).
* **Flugauswertung** (Esc, im Flug): Barogramm und Vergleich mit allen KI-Piloten: Anteil Kreisflug, mittleres Steigen, Gleitzahl und Schnitt im Vorflug, Zahl der Bärte.

**Wetter.** Jede Lage ist ein Morgen-Temp (Temperatur über der Höhe, Inversion, Taupunkt, Wind). Daraus rechnet der Sim zu jeder Uhrzeit Thermikbeginn, Basis (125 m je Kelvin Spreizung), Thermikobergrenze und ob Quellwolken oder Blauthermik entstehen. Lagen: schwache Thermik, guter Thermiktag, Rekordtag, Blauthermik, windig mit Hangaufwind, Wolkenstraßen, labil mit Schauern und Gewittern, Konvergenzlinie, Föhn mit Leewellen. „Neuer Wettertag“ würfelt die Werte innerhalb der Lage neu. Das **Wetterbriefing** im Menü zeigt für genau diesen Tag Thermikfenster, Stundentabelle und Temp-Diagramm, dazu Hinweise auf Wolkenstraßen, Überentwicklung, Schauer, Konvergenz und Wellen.

**Landschaft:** Nordrhein-Westfalen im Maßstab 1:1 mit dem niedersächsischen Teil des Teutoburger Waldes, 256 × 256 km, aus freien Höhen- und OpenStreetMap-Daten: Städte, Wälder, Rhein, Kanäle und Seen, Autobahnen, Bahnlinien, 89 Flugplätze, rund 4900 Windräder und 18 Wahrzeichen (Kölner Dom, Hermannsdenkmal, Zollverein, Rheinturm ...). Startplatz ist **Borken-Hoxfeld (EDLY)**. Der Kamm des Teutoburger Waldes ist von Hörstel bis Horn auf 1070 bis 1370 m angehoben und trägt bei Südwestwind über gut 100 km durchgehend. Autos, Züge und Schiffe fahren, über den Kraftwerken steht Dampf (`scripts/world/traffic.gd`). Straßen, Häuser und Wald entstehen in der Nähe der Kamera; Thermik wird nur in 48 km Umkreis um die Flugzeuge gerechnet. Die Pisten sind im Spiel mindestens 1000 m lang, damit Winde und Schlepp Platz haben. Wohnhäuser stehen dort, wo in echt Siedlungen sind, aber nicht jedes einzeln; Gebäude ab etwa 900 m² Grundfläche (rund 137.000), 5.750 Kirchen, 1.030 Burgen, Schlösser und Ruinen, Mühlen, Wassertürme, Türme, Stadien, Klöster, Talsperren und 390 große Brücken stehen an ihrem echten Platz mit vereinfachten Modellen. Außerhalb von NRW und Niedersachsen gibt es nur Gelände und angedeuteten Wald. Karte neu bauen: [tools/map/README.md](tools/map/README.md).

Flugzeugtypen: Rennklasse 15 m mit Wölbklappen (Gleitzahl etwa 43, bis 150 kg Wasserballast), Clubklasse ohne Klappen (etwa 34), Doppelsitzer für die Schulung, Eigenstarter 18 m, Offene Klasse 25 m (bis 190 kg Wasser), Ka 8 und ASK 13. Einziehfahrwerk bremst ausgefahren etwas.

**Realismus** (Einstellungen): Einsteiger (alle Hilfen, Wind exakt, Thermikanzeige erlaubt), Fortgeschritten (Wind nur aus dem Kreisflug geschätzt) oder Realistisch (ohne Ruder-Assistenten und ohne Thermikanzeige). Die Einzelschalter lassen sich danach weiter ändern.

## Streckenflug, Überflüge und Eigenstarter

* **Freies Ziel und Strecke:** Auf der Karte (M) oder mit der Platztaste ein Ziel wählen. Der Rechner zeigt Entfernung, Kurs und Ankunftshöhe mit 200 m Reserve, dem Wind und dem MacCready-Wert und warnt mit „Berg!“, wenn Gelände im Gleitweg liegt. Der Wind kommt zuerst aus der Vorhersage und nach dem Kreisen aus der eigenen Messung, wie in echt.
* **Hangflug:** Der Hangaufwind reicht je nach Hanghöhe unterschiedlich hoch: über einem niedrigen Hügel nur knapp darüber, am hohen Kamm mehrere hundert Meter.
* **Überflug am Platz:** Wird in jedem Flug an jedem Platz erkannt (über 160 km/h, unter 60 m, längs der Bahn). Bis zu 100 Punkte: 30 für die Fahrt (über der Höchstfahrt keine), 20 für die Höhe, 10 für die Lage zur Bahnmitte, 20 für das Hochziehen und 20 für die Landung danach auf demselben Platz. Zum Üben gibt es im Menü den Modus „Überflug am Platz“ mit Start in der Luft.
* **Tiefflugstrecken** (Modus im Menü): Teuto-Kamm, Hermann, Rursee, Rhein, Möhnesee und Baldeneysee, mit Toren, festem Wetter und Bestzeit je Flugzeugtyp. Jedes verfehlte Tor kostet 10 s, „Zurück an den Start" im Menü (Esc) startet sofort neu. Achtung: Dichter Wald ist ein Hindernis.
* **Eigenstarter (18 m):** startet mit der Startart „Eigenstart“ ohne Schlepp und steigt mit Motor gut 4 m/s. Der Motor dient auch als Heimkehrhilfe: Er braucht rund 15 s und gut 10 m Höhe, bis er läuft. Bei ausgefahrenem, stehendem Propeller gleitet das Flugzeug weniger als halb so weit, und manchmal springt er nicht an. Deshalb immer mit einem landbaren Feld in Reichweite und spätestens in 300 m Höhe anlassen. Der Kraftstoff reicht für rund 20 Minuten. Ab dem Anlassen zählt die Strecke nicht mehr für Rennen, freie Wertung und Abzeichen. Motorstörungen sind in den Einstellungen abschaltbar.
* **Hilfen abschaltbar:** Realismusstufe, alter ausführlicher Anzeigekasten, Motorstörungen, Assistenten für Seitenruder und Kreisflug sowie der Zeitraffer (X) sind einzeln wählbar.

## Streckenflugrechner (LX)

Unten rechts sitzt ein Streckenflugrechner nach dem Vorbild der LXNAV-Geräte LX80xx/90xx. Er ersetzt die kleine Karte; Taste 8 schaltet zwischen normal, groß und „nur Karte“ um. Bedient wird er mit den Tasten 2 bis 7 oder mit der Maus, sobald der Zeiger sichtbar ist.

| Taste | Gerät | Wirkung |
|---|---|---|
| 2 | MODE | nächste Hauptseite: Info, Near, Statistik, Platz, Wendepunkt (WP), Aufgabe. Im Menü: zurück |
| 3, 4 | AUF, AB | Unterseite blättern, in Listen und Menüs wählen, Werte verstellen |
| 5 | MENÜ | Menü öffnen, Auswahl ausführen |
| 6, 7 | Zoom | Karte näher, weiter (auf der FLARM-Seite: Reichweite) |

* **Platz, WP, Aufgabe** merken sich je ein eigenes Ziel und haben sechs Unterseiten: Karte, Karte mit zwölf Feldern, Seitenansicht mit Gelände und Gleitpfaden, FLARM-Radar, Zielseite mit Bahn und Landerichtung, Kreisflug. Beim Kurbeln erscheint die Kreisflugseite von allein.
* **Endanflugsymbol** oben links: jeder Winkel steht für 5 % über (grün, nach oben) oder unter dem Gleitpfad. Darunter der MacCready-Wert und die Ankunftshöhe über der Sicherheitshöhe. Gelb darüber: Abstand zum Gelände unterwegs, wenn er kleiner ist. Buchstaben im Rennen: A oder S vor dem Abflug (A = es gilt eine Höchsthöhe, die Zahl ist dann der Abstand dazu), T nach dem Abflug.
* **Marken auf der Kurslinie**: grün = dort ist der Gleitpfad erreicht, gelb = dort mit MacCready 0, rot = dort steht Gelände im Weg.
* **Zentrierhilfe** beim Kreisen: dicke Punkte steigen besser, schwarz ist die beste Stelle. Rot über, gelb nahe, blau unter dem MacCready-Wert.
* **Felder belegen**: Menü, „Felder dieser Seite belegen“. Rund 80 Werte stehen zur Wahl, jede Seite wird einzeln gespeichert.
* **Menü**: MacCready (auch als Vorschlag aus den letzten vier Aufwinden), Sicherheitshöhe, Sicherheits-MC, Mücken, Ziel- und Streckenwahl, Kartenebenen, FAI-Flächen, Position merken, Stoppuhr, Töne, Sprachausgabe (ab Werk aus).
* **Gebietsaufgaben**: Unter „Aufgabe bearbeiten“ lassen sich die Punkte in den Gebieten verschieben oder passend zur Mindestzeit setzen. In einem Gebiet schaltet erst der erreichte Punkt oder „Weiter zum nächsten Gebiet“ um.
* **Instrumente**: blaue Marke am Vario = MacCready, grünes T = Mittel des letzten Aufwinds, blaue Marke am Fahrtmesser = Sollfahrt.

Am Gerät nicht nachgebildet: Funk- und Transponderbedienung, Wetterkarten, Logger, Team-Code, künstlicher Horizont.

### Lufträume

120 Lufträume in und um NRW aus dem amtlichen Datensatz der DFS (Stand 24.12.2026) mit echten Grenzen, Höhen und Betriebszeiten: Kontrollzonen (CTR), Luftraum C und D, Beschränkungsgebiete (ED-R), TMZ, RMZ, Segelflugsektoren und Fallschirmsprunggebiete. **Nur für den Simulator, nicht für echte Flüge.** Abschalten: Einstellungen, „Lufträume anzeigen und vor dem Einflug warnen“.

* **Karten:** Rand in der Farbe der Klasse (CTR magenta, C rot, D blau, ED-R dunkelrot, Segelflugsektor grün) mit Untergrenze in Metern. Auf der großen Karte (M) zeigt der Mauszeiger Namen, Höhen und Status an dieser Stelle.
* **Warnung:** 45 Sekunden vor dem Einflug, auch beim Steigen unter einem Luftraum. Gewarnt wird vor CTR, C, D und ED-R. Beim Kreisen zählt die Drift, nicht die augenblickliche Richtung.
* **Freigabe:** über Funk (Taste 0) oder mit zweimal Taste 5 im Rechner anfragen, der Lotse antwortet, danach zurücklesen (Taste 0, dann 1). Wem das zu viel ist: „Freigaben im Rechner sofort erteilen“ in den Einstellungen (nicht im Rennen). Für ED-R gibt es keine, dort lässt sich die Warnung 5 Minuten stumm schalten.
* **Rechner:** Info, vierte Unterseite: alle Lufträume an dieser Stelle als Säulen. Menü, „Lufträume“: die nächsten mit Entfernung, Freigabe und Wochentag. Die Seitenansicht zeigt sie auf dem Kurs. Neue Felder: LR.oben, Luftraum, LR.Dis.
* **Wochentag** (Werktag, Samstag, Sonntag; Vorgabe Samstag) entscheidet über die Betriebszeiten. Samstags ist zum Beispiel die Senne offen.
* **Vereinfacht:** „HX“ gilt bei Kontrollzonen und TMZ als werktags aktiv, bei Segelflugsektoren als am Wochenende offen; NOTAM-Gebiete ruhen. TMZ und RMZ darf man durchfliegen. Im Rennen gelten Lufträume, die KI fliegt außen herum, und jeder Einflug ohne Freigabe kostet fünf Minuten (abschaltbar; im Mehrspieler, am Hang und auf Tiefflugstrecken ist der Kurs freigegeben). Über dem angehobenen Teutoburger Wald wird bis 600 m über Grund nicht gewarnt, weil der Kamm dort höher liegt als in Wirklichkeit. Niederländische und belgische Lufträume fehlen weitgehend.

Daten: © DFS Deutsche Flugsicherung GmbH, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), OpenAir-Fassung von XCSoar, für den Simulator zugeschnitten und vereinfacht.

Die Fahrwerkwarnung kommt wie beim LX-Vario nur, wenn das Rad drin ist und unter 200 m die Bremsklappen offen sind. Offene Bremsklappen beim Start oder bei laufendem Motor werden ebenfalls gemeldet.

## Rund um den Flug

* **Flug nochmal ansehen** (im Flug: Esc): der eigene Flug in 3D mit freier Kamera, Zeitraffer und Sprung zum nächsten Bart. **Geist:** Auf Tiefflug- und Rennstrecken fliegt die eigene Bestzeit durchsichtig mit.
* **Flugauswertung mit Lerneffekt** (im Flug: Esc): schätzt je Ursache die verlorene Zeit (spät oder schlecht zentriert, zu lange geblieben, schwacher Bart, falsche Vorfluggeschwindigkeit, Umweg), gibt einen Tipp und springt mit „ansehen“ an die Stelle in der Wiederholung.
* **Wetter im Tagesverlauf:** Schirmbewölkung zieht auf, die Lage „Kaltfront zieht durch“ bringt Schauer, Böen, Winddreher und dahinter frische Luft; am Abend breite, ruhige Thermik.
* **Mücken und nasse Flügel** kosten Leistung. Mückenputzer (Taste 9) und Trocknen helfen.
* **Stromleitungen:** echte Freileitungen aus OpenStreetMap, mit Warnung. Berühren heißt Bruch.
* **Lufträume im Rennen:** Die KI fliegt außen herum. Wer länger als fünf Sekunden ohne Freigabe drin ist, bekommt fünf Minuten Strafzeit.
* **Funk** (Taste 0): Platzrunde, Überflug, Freigaben einholen und zurücklesen, Wetterauskunft, Mitflieger fragen, Rückholer rufen. Die anderen funken auch.
* **Hangflug-Wertung:** 15 oder 60 Minuten am Hang, gewertet werden die Kilometer. Neue Tiefflugstrecken an Rhein, Möhne und Baldeneysee.
* **Cockpit:** Instrumente, Kompass, FLARM, Wollfaden und Streckenflugrechner sitzen im Brett. Mausrad = näher heran.
* **Betrieb am Platz:** Startwagen, Helfer an der Fläche, Windenfahrer, Lepo, winkende Zuschauer. Nach einer Außenlandung kommt auf Funkruf der Rückholer mit dem Anhänger.
* **Neue Flugzeuge:** Ka 8, ASK 13 und ein Offene-Klasse-Flugzeug mit 25 m Spannweite.

Fast alles davon lässt sich in den Einstellungen abschalten.

## Weitere Spielinhalte

* **Grand Prix** (Modus im Menü): Startfenster öffnet für alle zugleich, die Zeit läuft ab dann für jeden, Punkte nach Platz (je geschlagenem Zielankömmling einer, Sieger einer extra), eigene Serie.
* **Wegpunkte:** rund 26.000 echte Namen mit Lage: Dörfer, Weiler, Burgen, Schlösser, Klöster, Kirchen, Seen, Wälder, Berge, Türme, Mühlen, Autobahnkreuze, Bahnhöfe, Ausflugsziele, dazu die Wendepunkte der Platzmeisterschaft EDLY 2026. In der Landschaft stehen Schilder (Dichte unter Einstellungen „Ortsnamen im Flug“), auf der großen Karte (M, Mausrad) erscheinen beim Hineinzoomen immer mehr.
* **Aufgabeneditor** (Menü, unter der Aufgabenwahl): Wendepunkte auf der Karte anklicken (rasten an den sichtbaren Wegpunkten ein) oder im Suchfeld finden (Doppelklick hängt an), Mausrad zoomt, mittlere Maustaste schiebt, ziehen, Rechtsklick löscht; Racing oder Gebietsaufgabe mit Radien und Mindestzeit. Eigene Aufgaben stehen danach in der Liste (`user://aufgaben.cfg`) und gehen im Mehrspieler an alle.
* **Freie Wertung** wie WeGlide: nach jedem freien Flug die längste Strecke über bis zu sechs Schenkel plus Bonus für das größte FAI-Dreieck (0,3 je km) oder Hin-und-Rück (0,2 je km); Bestenliste im Menü, Wert auch in der Flugauswertung.
* **Leistungsabzeichen** (Menü): Silber, Gold und Diamanten nach FAI, automatisch aus dem Flugschreiber geprüft.
* **Flugschule** (Menü): neun Übungen mit Auswertung (Fahrt halten, Kurven, Abriss, Trudeln, Platzrunde, Seilriss im Schlepp, Seilriss und Windenausfall an der Winde, Außenlandung, Thermik zentrieren); wiederholen im Menü (Esc). Seilriss und Windenausfall kommen jedes Mal in einer anderen Höhe (tief: geradeaus landen, mittel: verkürzte Runde, hoch: Platzrunde). Trudeln ist im Flugmodell ein eigener Zustand: Einleiten mit vollem Ziehen und Treten im Abriss, Ausleiten mit Gegenseitenruder und Drücken; das Schulflugzeug und die Clubklasse kommen beim Loslassen von selbst heraus.
* **Blase des Piloten** (Gag, in den Einstellungen abschaltbar): füllt sich in 25 Minuten. Ist sie voll, wird der Pilot nervös und zappelt am Knüppel. Taste 1 benutzt die Pinkeltüte, noch einmal Taste 1 wirft sie ab, mit Meldung, wo sie einschlägt.
* **FLARM**: Vorhersage beider Flugbahnen 20 s voraus (mit Kurvenflug, damit Kreisen im selben Bart nicht warnt), Warnstufen unter 18, 13 und 8 s, Ring mit Richtungsanzeige und Ton. **Zusammenstöße** zwischen Flugzeugen (abschaltbar; geprüft werden Paare mit einem Menschen). Die KI weicht aus.
* **Grafik**: Qualitätsstufe (Niedrig bis Sehr hoch: Schatten, Kantenglättung, Auflösung, Geländedetail, Bäume, Wolken), Sichtweite 10 bis 60 km, Bildrate begrenzen.
* **Grafikstil** (Einstellungen, auch im Flug umschaltbar): *Low-Poly* mit kantigen Wolken und flacher Basis, Facetten im Gelände, Hecken, dichtem Laub- und Nadelwald, kräftigen Farben, klarer Sicht und Schatten von Bergen, Wald und Häusern; oder *Klassisch* wie früher. Farben und Formen stecken in `shaders/terrain.gdshader`, `cloud.gdshader` und `tree.gdshader`, Licht und Dunst in `Sky3D.set_look`. Die Feldgrenzen rechnen Shader (`field_uv`) und Spiel (`Terrain.field_cell`) gleich; wer eines ändert, muss das andere mitziehen.
* **Welt**: Straßen, Bahnlinien, Flüsse (in 3D und auf der Karte), Windparks mit drehenden Rotoren, Dörfer und Einzelhöfe, Jahreszeit (Frühjahr mit Raps, Herbst abgeerntet, Laubfärbung, schwächere Thermik).
* **Geräusche**: Schleppmotor, Windenseil, Ausklinken, Fahrwerksmotor, Aufsetzen und Rollen, Regen auf der Haube, Abrissschütteln, Signaltöne (Wendepunkt, Ziel, Countdown vor dem Startfenster, FLARM).
* **Fenstergröße**: Menü und Anzeigen wachsen mit dem Fenster (Grundgröße 1600 x 900), zusätzlich einstellbar unter Einstellungen „Menü und Anzeigen“ (70 bis 160 %). Bei großen Fenstern rechnet das Spiel die 3D-Grafik mit begrenzter Auflösung und skaliert sie mit FSR hoch, damit es nicht ruckelt (abschaltbar).
* **Spielstände** (Menü „Spielstände“ oder im Flug F5 schnell speichern, F9 schnell laden): beliebig viele Plätze mit Namen, Überschreiben und Löschen. Gesichert werden alle Flugzeuge mit KI und Wertung, Thermik, Wetter und Uhrzeit; nach dem Laden geht es genau dort weiter. Nicht im Mehrspieler, in der Flugschule und während der Starts am Boden.
* **Doppelsitzer**: Schulflugzeug als dritter Typ. Im Mehrspieler kann man in der Lobby „hinten bei X“ wählen, wenn X einen Doppelsitzer fliegt; Taste Punkt übergibt bzw. übernimmt die Steuerung.

Automatische Gesamtprüfung (alle Flugzeuge KI, achtfache Geschwindigkeit, Physik unverändert mit 1/120 s):
```
godot --headless --path . -- --auto-race=race,0,tow,200          # Modus, Aufgabe, Start, Minuten[, Wetter, Tag]
godot --headless --path . -- --lesson-test=all                   # Flugschule von einem "Schüler" fliegen lassen
TRACE_LAUNCH=1 godot ... --auto-race=...                         # Starts sekundenweise protokollieren
```

## Fluggefühl

* **Rollverhalten** an echte Werte angepasst: 45° zu 45° Querlage in etwa 4,5 s bei 90 km/h (alle drei Typen).
* **Thermik hebt den Flügel**: Die Luft wird an beiden Flügelspitzen abgetastet; steigt sie an einer Seite stärker, hebt sich dieser Flügel (Wink zum Einkreisen: zum gehobenen Flügel hin drehen).
* **Schütteln vor dem Abriss** (etwa 3° Anstellwinkel vorher), weiche Ruder, Warnung und Ton.
* **Bodeneffekt** beim Abfangen (man schwebt), **Windgradient** über Grund (unter 100 m weniger Wind, bei der Landung Fahrt zugeben), mechanische Turbulenz bodennah bei Wind, kräftigere Turbulenz im und am Bart.
* **Körpergefühl** (abschaltbar): Kopf sinkt beim Ziehen etwas ein, Stöße bei Böen, Schütteln in Turbulenz, im Cockpit dreht der Kopf in die Kurve und folgt der Lage leicht verzögert; Haubenkanten und Instrumentenbrett als Lagebezug.
* **Tastatur**: kurzes Tippen gibt kleine Ausschläge, Halten große; wahlweise bleibt der Knüppel stehen (Komma mittet). **Joystick und Pedale** unter Einstellungen zuordnen (Achsen, umkehren, Totzone, Kurve, Joystick-Tasten belegbar).
* **Realismus „Fortgeschritten“**: der Seitenruder-Assistent gleicht das negative Wendemoment nur noch zur Hälfte aus.
* **Fahrtgeräusch** lauter und heller mit der Fahrt, Pfeifen bei hoher Fahrt, Klappern nahe VNE, Bremsklappenrauschen.
* Mauszeiger im Flug ausgeblendet (im Menü sichtbar).

## Mehrspieler im Netzwerk (LAN)

Bis zu 8 Menschen plus bis zu 12 KI-Flugzeuge, im freien Streckenflug oder im Rennen. Hauptmenü, *Mehrspieler im Netzwerk (LAN)*: Einer eröffnet das Spiel und legt Modus, Aufgabe, Wetter und KI fest, die anderen finden es automatisch in der Liste (oder per IP), wählen ihr Flugzeug und haken *Bereit* an. Im Flug: Eingabetaste = Chat, Tab = Kamera auf andere, Esc = Menü (ohne Pause). Der Host holt über Esc alle zurück in die Lobby.

Aufbau (`scripts/net/`):
* `net.gd` (Autoload `Net`): ENet über UDP 47010, Spielsuche per Broadcast auf UDP 47011, Lobby, Versionsprüfung.
* `net_game.gd`: Jeder rechnet sein eigenes Flugzeug und schickt 20-mal pro Sekunde den Zustand; die anderen zeigen es 120 ms verzögert und interpoliert (`Glider.make_remote`). Der Host rechnet KI, Rennuhr und Tageszeit und schickt alle 5 s den Thermikbestand (`ThermalField.snapshot`), die Clients würfeln selbst keine Bärte. Wer ein Flugzeug rechnet, wertet es auch (Startlinie, Wendepunkte) und meldet den Fortschritt einmal pro Sekunde.

Selbsttest mit zwei Prozessen auf einem Rechner:
```
godot --headless --path . -- --mp-host [--mp-race] [--mp-tow|--mp-winch] --mp-seconds=40 &
godot --headless --path . -- --mp-join=127.0.0.1 --mp-seconds=35
```
Beide geben alle 10 s Positionen, Rennzeit und eine Prüfsumme der Thermik aus; die Werte müssen übereinstimmen (Positionen bis auf wenige Meter). `godot --path . -- --lobbyshot` (bei laufendem Host) fotografiert Spielsuche, Lobby und Flug.

## Tipps zum Fliegen

* **Fahrt mit dem Höhenruder, nicht mit der Nase:** Das Höhenruder stellt den Anstellwinkel ein. Mit F/G oder T trimmen, dann bleibt die Fahrt ohne Tastendruck stehen.
* **Thermik finden:** Unter frischen, kompakten Wolken steht meist Aufwind, zerfaserte Wolken sind oft schon tot. Kreisende Flugzeuge und Vögel verraten Bärte.
* **Auskurbeln:** Bei Steigen kurz geradeaus, bis es nachlässt, dann mit 40 bis 45° Querneigung und knapp 90 km/h einkreisen. Wo das Variometer am stärksten piept, den Kreis kurz öffnen (weniger Querneigung), danach wieder schließen. Der orange Punkt am Variometer zeigt das Mittel der letzten 20 s.
* **Wölbklappen:** Im Kreis +1 oder +2, im Vorflug 0 bis -2. Das HUD empfiehlt die Stufe für die aktuelle Fahrt.
* **Sollfahrt:** MacCready auf das erwartete Steigen stellen und der Anzeige "schneller/langsamer" folgen; im Fallen schneller, im Steigen langsamer.
* **Wolkenstraßen und Konvergenzlinien:** Liegen sie ungefähr auf Kurs, darunter geradeaus fliegen und langsamer werden, wo es steigt. Zwischen Straßen sinkt es.
* **Überentwicklung und Schauer:** Wenn sich Quellwolken ausbreiten, stirbt die Thermik im Schatten. Unter Regen fällt die Luft kräftig; an der Böenfront davor steigt sie oft.
* **Welle:** Bei Föhn startet der freie Flug im Steigband hinter den Bergen. Nase in den Wind, so langsam wie sicher möglich, und am Band entlang dorthin, wo es am besten steigt. Die Linsenwolken zeigen, wo die Wellenberge stehen. Unter Kammhöhe liegt der Rotor.
* **Wasser:** An starken Tagen voll tanken (schneller im Vorflug), bei schwacher Thermik oder tief mit K ablassen.
* **Instrumente:** Der Endanflugrechner zeigt die Ankunftshöhe über dem Ziel (mit MacCready und Wind). Im Geradeausflug piept der Sollfahrtton, wenn man zu schnell ist, und brummt, wenn man zu langsam ist. Im Kreis zeigt der Thermikassistent, auf welcher Seite es besser steigt.
* **Außenlanden:** Unter 450 m Feld aussuchen, ab 300 m fest entschieden. Gut sind Stoppelfelder (gelblich) und Wiesen, frisch gepflügter Acker (braun) geht, hoher Mais (dunkelgrün) nicht. Eben oder leicht bergauf und gegen den Wind landen; das HUD nennt das Feld voraus.
* **Landen:** Gegen den Wind (Windsack am Platz), etwa 95 km/h, mit den Bremsklappen den Gleitweg steuern, Klappenstellung beim Abfangen stehen lassen. Unter 25 m erscheinen Radhöhe und Sinken unter dem Kompass, dann der Hinweis „Jetzt abfangen". S drücken rundet den Gleitweg ab, danach loslassen und bei zunehmendem Sinken wieder kurz nachziehen, bis das Flugzeug sich setzt. Die **Abfanghilfe** (Einstellungen, in Stufe Realistisch aus) sorgt dafür, dass die Taste dabei nicht wieder in die Höhe führt und die Nase nach dem Loslassen stehen bleibt; von allein landet das Flugzeug nicht. Zum Durchstarten die Bremsklappen einfahren und weiterziehen. Ohne die Hilfe hat man den rohen Knüppel, gedacht für Joysticks. **Maus oder Touchpad** können im Endteil den Knüppel übernehmen (Einstellungen, „Landen mit Maus oder Touchpad"): zu dir ziehen hebt die Nase, anhalten hält sie. Sinken über 4 m/s oder zu viel Querneigung beim Aufsetzen enden mit Bruch.

## Technik

* Flugmodell: 6 Freiheitsgrade mit Auftrieb, Widerstand, Momenten und Strömungsabriss, Wind und Aufwind wirken über die Anströmung. Feste Physikrate 120 Hz, unabhängig von der Bildrate. Details und Annahmen: [docs/FLUGPHYSIK.md](docs/FLUGPHYSIK.md)
* Aufbau, Projektstruktur und Entwicklungsphasen: [docs/PLAN.md](docs/PLAN.md)

### Tests

```
tests/run_all.sh                                                 # alles, sechs Prozesse nebeneinander, etwa 20 s
godot --headless --path . -s tests/run_tests.gd                  # alles nacheinander
godot --headless --path . -s tests/run_tests.gd -- --only=test_motor,test_navigator
```
Prüft Polare, Klappen, Stabilität, Strömungsabriss, Energieumwandlung, Zeitschritt-Unabhängigkeit, Thermik- und Hangmodell (Bartprofil, Windversatz), Wettermodell (Basis, Inversion, Blauthermik, Tagesgang), Wolkenstraßen, Überentwicklung und Schauer, Konvergenzlinie, Leewellen, Wasserballast, Windschätzung, Renn- und Gebietsaufgabenwertung, Feldbewertung, Flugstatistik, Landung, Hangflugstrecke und KI sowie Trimmtaste, Navigation, Eigenstarter, Überflug, Tiefflugstrecken und Abfangen mit Taste und Maus (rund 2.500 Prüfungen, die meisten davon an den Stromleitungen).

Im laufenden Spiel prüfen (Landung mit Taste und mit Maus, Tasten, Menü, Blase, Wertungen, Cockpit, Funk, Geist, Rückholer; etwa 60 s):
```
tests/play.sh
```

Rennen nur mit KI simulieren (ohne Grafik):
```
godot --headless --path . -s tools/sim_race.gd -- <Aufgabe 0..8> <Wetter> <Minuten> [Anzahl] [Intervall] [Tag]
# 4 = Hangflugstrecke, 5 = Teuto-Marathon (beide Wetter "wind"), 8 = Gebietsaufgabe; Tag = anderer Wettertag (0, 1, 2 ...)
# TRACE=0,3 davor protokolliert diese Flugzeuge alle 5 s
godot --headless --path . -s tools/sim_race.gd -- 0 normal 120
```

Windenstart und F-Schlepp prüfen (erstes Flugzeug mit Startassistent, Rest KI; Ausklinkhöhen und Seilkräfte):
```
godot --headless --path . -s tools/sim_launch.gd -- <winch|tow> [Anzahl] [Wetter] [Sekunden]
TRACE=0 TRACE_DT=0.5 godot ...   # Flugzeug 0 alle 0,5 s protokollieren
MANUAL=0.6 godot ...             # Flugzeug 0 ohne Startassistent mit festem Höhenruder (NOGUARD=1: ohne Abrissschutz)
```

Spielstände prüfen (Rennen mit Schlepp, nach den Starts speichern, weiterfliegen, laden, vergleichen):
```
godot --headless --path . -- --save-test
```

Automatischer Kurztest mit Bildschirmfotos (speichert nach `~/Library/Application Support/Godot/app_userdata/Thermik/`):
```
godot --path . -- --autotest          # freier Flug
godot --path . -- --autotest --race   # Rennen
godot --path . -- --autotest --race --launch=tow   # Rennen mit F-Schlepp (bzw. --launch=winch)
godot --path . -- --autotest --ridge  # Hangflugstrecke
godot --path . -- --autotest --thermals  # mit Thermikanzeige
godot --path . -- --autotest --weather=welle --time=13.5   # beliebige Lage und Uhrzeit
godot --path . -- --autotest --circle --analysis   # Kreisen (Thermikassistent) und Flugauswertung
godot --path . -- --autotest --look=0   # Grafikstil (0 klassisch, 1 Low-Poly)
godot --path . -- --autotest --sky      # mit Himmelsblick
godot --path . -- --autotest --at=Köln,500,60   # an einem Ort: Name (Leerzeichen als _), Höhe über Grund, Kurs
godot --path . -- --briefshot          # Wetterbriefing
```

### Gespeicherte Daten

Unter `~/Library/Application Support/Godot/app_userdata/Thermik/`:
`settings.cfg` (Optionen, Tasten), `records.json` (Bestzeiten, Rekorde), `flights/*.igc` (Flugspuren als einfache Textdateien), `spielstaende/*.sav` (Spielstände), `geister/*.geist` (eigene Bestzeiten für den Geist).

## Fehlerbehebung

* **Startet nicht / "godot: command not found":** `brew install --cask godot`. Der Starter erwartet Godot unter `/Applications/Godot.app`.
* **Starter zeigt nichts, nachdem der Ordner verschoben wurde:** `./tools/make_launcher.sh` erneut ausführen.
* **Keine Töne:** Lautstärken im Menü unter Einstellungen prüfen; das Variometer piept nur bei Steigen (Sinkton ab -2 m/s ist abschaltbar).
* **Ruckeln:** Anzahl der KI-Flugzeuge im Menü verringern. Die Bildrate steht klein rechts über der Karte.
