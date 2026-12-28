# Umsetzungsplan (Stand 16.12.2026)

Auftrag: Fehler im F-Schlepp beheben, dann Ideen 2, 4, 5, 6, 8, 9, 10 aus `IDEEN.md`, Doppelsitzer im Mehrspieler, Welt und Ton, schnelle Kleinigkeiten. Nach jedem Schritt: Tests (`tests/run_tests.gd`), bei Bedarf Simulation und Bildschirmfoto, dann abhaken.

## Phase 0: Fehler (zuerst)
- [x] 0.1 Schleppflugzeug hebt weit vor dem Segler ab: Segler muss zuerst abheben (Segler etwa 70 km/h, Schlepper etwa 100 km/h), Segler hält sich knapp über der Bahn
- [x] 0.2 Flugzeuge starten nicht gleichzeitig: alle in einer Welle nebeneinander starten (Bahnen je nach Teilnehmerzahl)
- [x] 0.3 Grüne Ebene ab etwa 300 m: das Umland-Ersatzgelände liegt als Fläche über dem tiefen Gelände der neuen Karte; nur noch außerhalb der Karte

## Phase 1: Grafik und Leistung (Idee 2)
- [x] 1.1 Grafikstufen (Niedrig, Mittel, Hoch, Sehr hoch): Schatten, Kantenglättung, Auflösungsskalierung, Wolkenanzahl
- [x] 1.2 Sichtweite einstellbar (Detailstufe Gelände, Wald, Wolken, Kamera-Fernebene, Dunst)
- [x] 1.3 Bildrate begrenzen, FPS-Anzeige ein/aus

## Phase 2: Kleinigkeiten (Liste 13)
- [x] Radbremse eigene Taste
- [x] Kamera auf nächsten Mitspieler
- [x] Kleine Karte zoombar
- [x] Wendepunkt-Ton
- [x] Kompassrose im HUD
- [x] Sonnenuntergang im Briefing
- [x] Bruch-Erklärung (Fahrt, Sinken, Querlage beim Aufschlag)
- [x] Zuletzt benutzte Host-Adressen
- [x] Countdown-Ton vor Öffnung des Startfensters

## Phase 3: FLARM und Kollisionen (Idee 4)
- [x] 3.1 FLARM-Vorhersage (Position, Geschwindigkeit, Kurvenflug), drei Warnstufen, Richtung
- [x] 3.2 Anzeige (Ring mit Richtungs-LEDs) und Ton
- [x] 3.3 Kollisionen zwischen Flugzeugen (Einstellung: aus, nur Warnung, Zusammenstoß; im Mehrspieler vom Host)
- [x] 3.4 KI weicht aus

## Phase 4: Aufgabeneditor (Idee 6)
- [x] 4.1 Auf der großen Karte Punkte setzen, verschieben, löschen; Typ Racing oder AAT mit Radien und Mindestzeit
- [x] 4.2 Speichern und Laden eigener Aufgaben
- [x] 4.3 Im Einzelspiel und in der Lobby wählbar, im Mehrspieler an alle verteilt

## Phase 5: Grand Prix (Idee 8)
- [x] 5.1 Modus: gemeinsamer Start (Startlinie öffnet für alle zugleich, keine Höchsthöhe nach Regel), kürzere Aufgabe
- [x] 5.2 Punkte nach Platz (je geschlagenem Teilnehmer ein Punkt, Bonus für den Ersten), Serie über mehrere Rennen

## Phase 6: Freie Streckenwertung (Idee 10)
- [x] 6.1 Längste Strecke mit bis zu sechs Schenkeln aus der Flugspur, FAI-Dreieck und Hin-und-Rück als Bonus (WeGlide-Faktoren)
- [x] 6.2 Anzeige nach dem Flug und in der Auswertung, Bestenliste

## Phase 7: Leistungsabzeichen (Idee 5)
- [x] 7.1 Bedingungen Silber, Gold, Diamanten (vorher nachschlagen)
- [x] 7.2 Automatische Prüfung aus dem Flugschreiber, Fortschrittsseite im Menü, Urkunde

## Phase 8: Flugschule (Idee 9)
- [x] 8.1 Lektionsgerüst: Startsituation, Ziel, Bewertung, Tipp, sofort wiederholen
- [x] 8.2 Lektionen: Fahrt halten, Kurven, Langsamflug und Abriss, Trudeln (braucht Trudelmodell), Platzrunde, Seilriss Schlepp, Windenausfall, Außenlandung, Thermik zentrieren
- [x] 8.3 Trudeln und Spiralsturz im Flugmodell

## Phase 9: Doppelsitzer im Mehrspieler
- [x] 9.1 Doppelsitzer-Typ (Schulflugzeug)
- [x] 9.2 Zwei Spieler in einem Flugzeug: einer steuert, Übergabe per Taste, der andere sieht mit
- [x] 9.3 Lobby: Sitzplatz wählen

## Phase 10: Welt und Ton
- [x] 10.1 Straßen, Bahnlinien, Flüsse sichtbar und auf der Karte
- [x] 10.2 Dörfer dichter, Kirchtürme, Windräder
- [x] 10.3 Jahreszeit (Feldfarben, Thermikeinfluss)
- [x] 10.4 Töne: Schleppmotor, Winde, Seil, Fahrwerk, Aufsetzen und Rollen, Regen, Abrissschütteln, FLARM

## Phase 11: Gesamtsimulation und Verbesserung (Wunsch vom 16.12.)
- [x] 11.1 Alle Modi automatisch durchspielen: freier Flug, Rennen, AAT, Hang, Grand Prix, eigene Aufgabe; Start in der Luft, Winde, Schlepp; Einzelspiel und Mehrspieler (zwei Prozesse), Doppelsitzer, Flugschule-Lektionen
- [x] 11.2 KI-Rennen über mehrere Wettertage, Landungen nach dem Ziel, Neustarts
- [x] 11.3 Gefundene Fehler und Schwächen beheben, erneut prüfen
  - KI wählte bei der Außenlandung (Flugschule) ein Waldstück: Feldwahl prüfen
  - KI setzt bei der Platzrunde weit hinter der Landemarke auf (Einteilung zu hoch)

## Abschluss
- [x] README, LIESMICH, Spielordner neu bauen, Mehrspieler-Test

## Ergebnisse der Gesamtsimulation (16.12.2026)
Gefunden und behoben:
- Abgestellte Segler meldeten beim Start "gelandet"
- Seilkraft nur einmal je Physikschritt: im Zeitraffer instabil (Sollbruchstelle riss); jetzt in jedem Teilschritt, Zeitraffer im Start gesperrt
- Windenstart: Startpilot blieb knapp über dem Boden hängen (Steigflug erst ab 6 m); jetzt nach Zeit nach dem Abheben
- Boden am Flugplatz galt als Wald (Landebewertung)
- KI landete außen im Wald (nur Feldmitte geprüft) und flog im Anflug in ansteigendes Gelände; jetzt ganze Landestrecke und freier Anflugweg
- KI setzte weit hinter dem Aufsetzpunkt auf (Klappen beim Abfangen eingefahren, Bremslogik hinter dem Punkt); behoben
- Grand Prix: KI flog sofort nach dem Windenstart ab und landete wieder; jetzt mit sinnvoller Abflughöhe
- Wer kurz nach dem Abflug am Startplatz landete, war "außen gelandet"; jetzt Neustart erlaubt (wie im Wettbewerb), KI höchstens viermal
- Gebietsaufgabe: Gebiete überlappten; Mittelpunkte jetzt mindestens 38 km auseinander
- Flugschule: Abriss, Seilriss, Windenausfall, Platzrunde und Außenlandung wurden falsch bewertet; korrigiert

# Fluggefühl (Auftrag vom 17.12.2026, Steuerung mit Tastatur)
- [x] F1 Rollrate der Rennklasse und des Doppelsitzers an echte Werte (45 zu 45 Grad in 4 bis 5 s)
- [x] F2 Luft an beiden Flügelspitzen abtasten: Thermik hebt den Flügel (Roll- und Giermoment)
- [x] F3 Abrissschütteln und weiche Ruder kurz vor dem Abriss (Kamera, Ton, Warnung früher)
- [x] F4 Bodeneffekt (weniger induzierter Widerstand in Bodennähe, Schweben beim Abfangen)
- [x] F5 Windgradient über Grund (Wind nimmt zum Boden hin ab)
- [x] F6 Spürbare Luft: Kamera schüttelt in Turbulenz, Kopf folgt dem Lastvielfachen; mehr Turbulenz am Bartrand, im Lee, bodennah bei Wind
- [x] F7 Joystick und Pedale (Achsen zuordnen, Totzone, Kurve, umkehren)
- [x] F8 Tastatur: Knüppel bleibt stehen (wahlweise), kurzes Tippen = kleiner Ausschlag
- [x] F9 Negatives Wendemoment spürbar: Seitenruder-Assistent in "Fortgeschritten" nur halb
- [x] F10 Kopf dreht in die Kurve, Blick hinkt der Lage leicht nach
- [x] F11 Cockpit: Haubenrahmen und Instrumentenbrett als Lagebezug
- [x] F12 Fahrtgeräusch stärker und höher mit der Fahrt, Klappern bei hoher Fahrt, Bremsklappengeräusch
