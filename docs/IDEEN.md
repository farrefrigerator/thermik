# Thermik: Ideensammlung für die Weiterentwicklung

Stand: 16.12.2026. Grundlage: der aktuelle Code (Flugmodell, Wetter, KI, Start am Boden, Fahrwerk, LAN-Mehrspieler, 100-km-Karte), die frühere Recherche in `RECHERCHE_WETTER.md` und eine neue Recherche zu Condor 3, FAI-Regeln, Ausbildung (BGA, FAA), FLARM, Bordrechnern (LXNAV), Online-Wettbewerben (OLC, WeGlide) und Godot. Quellen stehen am Ende.

Jede Idee hat eine grobe Einschätzung:

* **Aufwand:** S (Stunden), M (ein bis zwei Arbeitstage), L (mehrere Tage), XL (Wochen)
* **Nutzen:** ★ nett, ★★ spürbar, ★★★ verändert das Spiel

---

## 0. Kurzfassung: meine zehn Favoriten

| # | Idee | Aufwand | Nutzen | Warum |
|---|---|---|---|---|
| 1 | **Joystick und Pedale** (Abschnitt 1.1) | M | ★★★ | Mit Tastatur ist Schleppen, Kreisen und Landen mühsam; Godot kann das von Haus aus |
| 2 | **Grafikstufen** für schwächere Windows-Rechner (11.1) | S bis M | ★★★ | Die große Karte kostet Leistung; ohne Regler wird es auf manchem Laptop ruckeln |
| 3 | **Mitspieler schleppt** (Mensch im Schleppflugzeug) (8.1) | L | ★★★ | Echtes Mehrspieler-Gefühl, wird in Sim-Foren oft gewünscht |
| 4 | **FLARM und Kollisionen** (5.1) | M | ★★★ | Mit acht Menschen im selben Bart Pflicht, und es ist ein echtes Cockpitgerät |
| 5 | **Leistungsabzeichen als Karriere** (10.1) | M | ★★★ | Silber, Gold, Diamant geben dem freien Flug ein Ziel |
| 6 | **Aufgabeneditor** auf der Karte (7.4) | M | ★★ | Eigene Strecken für jeden Tag und jede Runde |
| 7 | **Spielen übers Internet mit Tailscale** (8.4) | S | ★★ | Geht fast ohne Code |
| 8 | **Grand-Prix-Modus** für den Mehrspieler (7.2) | M | ★★ | Gleichzeitiger Start, Platzierungspunkte, sofort spannend |
| 9 | **Flugschule mit Lektionen** (9.1) | L | ★★ | Seilriss, Platzrunde, Trudeln: genau das, wofür Vereine Simulatoren nutzen |
| 10 | **Freie Streckenwertung wie OLC/WeGlide** (7.3) | M | ★★ | Der freie Flug bekommt eine Wertung, die Segelflieger kennen |

---

## 1. Steuerung und Bedienung

### 1.1 Joystick, Gamepad, Pedale (M, ★★★)
Heute nur Tastatur und Maus. Godot liest Analogachsen über `Input.get_axis()`; seit Godot 4.5 läuft die Controller-Unterstützung über SDL 3 auf Windows, macOS und Linux. Einschränkungen laut Doku: Pedale und HOTAS sind weniger getestet, Force Feedback gibt es nicht, unter Windows höchstens vier Geräte.
* Achsen frei zuordnen (Querruder, Höhenruder, Seitenruder, Bremsklappen, Wölbklappen), Richtung umkehren, Totzone und Kurve (Exponential) je Achse
* Kalibrierungsseite mit Live-Balken
* Pedale als eigenes Gerät; Bremsklappenhebel auf Schubregler-Achse
* Gamepad-Profil: linker Stick Knüppel, Schultertasten Seitenruder, rechter Stick Umsehen
* Nebeneffekt: Der Kreisflug-Assistent wird mit Joystick weniger nötig

### 1.2 Umsehen (S bis M, ★★)
* Kopf zur Kurveninnenseite drehen beim Kreisen (automatisch, abschaltbar), wie ein echter Pilot
* „Ausguck-Tasten“: kurz nach links, rechts, oben schauen (wichtig für Schlepp und Pulk)
* Kopfverfolgung über Webcam oder TrackIR (OpenTrack spricht ein UDP-Protokoll, das man lesen könnte)

### 1.3 VR (XL, ★★)
Godot hat OpenXR eingebaut. Ein Cockpit mit echten Instrumenten wäre Voraussetzung (siehe 5.4). Für ein Privatprojekt eher spät.

### 1.4 Kleinere Bedienpunkte (S, ★)
* Tastenbelegung als Profile speichern (Tastatur, Joystick, „Mitspieler am zweiten PC“)
* Pause im Einzelspiel auch beim Kartenblick
* Kurzer „Was neu ist“-Hinweis beim ersten Start einer neuen Version

---

## 2. Flugmodell und Flugzeuge

### 2.1 Trudeln und Spiralsturz (M bis L, ★★)
Das Flugmodell hat Strömungsabriss mit Wegkippen, aber kein ausgebildetes Trudeln. Die BGA hält gerade das für eine der wertvollsten Simulatorübungen, weil man im echten Flugzeug selten mehrere Ausleitungen üben kann und der Simulator nur bei richtiger Ausleitung (Seitenruder gegen, Knüppel nach vorn) wieder herauskommt.
* Autorotation bei Abriss mit Seitenruder in Drehrichtung, stabile Trudelbewegung, Ausleitung nach Lehrbuch
* Spiralsturz als Gegenstück (Fahrt steigt, Lastvielfaches steigt)
* Je Flugzeugtyp unterschiedlich gutmütig (Schulflugzeug trudelt kaum, Rennklasse giftiger)

### 2.2 Weitere Flugzeugtypen (je S bis M, ★★)
Eine neue `GliderParams`-Funktion genügt für die Flugleistung; dazu ein angepasstes Modell.
* **Doppelsitzer-Schulflugzeug** (Gleitzahl um 28, festes Rad, gutmütig): für die Flugschule und den Mehrspieler-Doppelsitzer (8.2)
* **Standardklasse** (15 m ohne Klappen, aber mit Wasser)
* **18-m-Klasse** und **Offene Klasse** (25 m, Gleitzahl über 50, träge im Rollen): lange Aufgaben werden damit realistisch schneller
* **Eigenstartfähiger Motorsegler oder Heimkehrhilfe** (Klapptriebwerk, „Turbo“): statt Außenlandung Motor ziehen, im Wettbewerb gilt der Motorstart dann als Landung (genau wie in den Regeln). Spannend, weil es die Entscheidung „noch einen Bart suchen oder Motor“ ins Spiel bringt
* **Index/Handicap** je Typ für gemischte Felder (siehe 7.1)

### 2.3 Feinheiten (je S bis M, ★ bis ★★)
* **Mücken und Regen** auf der Flügelvorderkante: messbar schlechtere Polare nach langem Flug oder im Schauer (Regen ist schon im Wetter)
* **Radbremse** als eigene Taste statt an die Bremsklappen gekoppelt
* **Seitengleitflug (Slip)** mit spürbar mehr Widerstand, als Landehilfe bei der Clubklasse
* **Schwerpunkt**: Pilotengewicht einstellbar, wirkt auf Trimmung und Stabilität
* **Bodenrollen realistischer**: Flügel liegt im Stand auf einer Seite, beim Anrollen kommt er hoch; Flügelhalter beim Schlepp
* **Nickschwingung im Schlepp** (Bugkupplung gegenüber Schwerpunktkupplung)

---

## 3. Start und Landung (Ausbau des Bestehenden)

### 3.1 Startunterbrechungen üben (M, ★★★)
Die FAA und die BGA behandeln Seilriss als Pflichtübung: im Schlepp je nach Höhe auf der Bahn landen, Umkehrkurve oder Feld voraus; an der Winde sofort nachdrücken, Fahrt aufnehmen, entscheiden. Windenausfälle passieren schneller als Schleppausfälle.
* Einstellung „Seilriss-Wahrscheinlichkeit“ oder gezielte Übung „Seilriss in 50 m / 150 m / 300 m“
* Windenausfall (Motor geht aus), zu schwacher Zug, Seil hängt (Ausklinken klemmt)
* Auswertung danach: Reaktionszeit, kleinste Fahrt, gewählte Option

### 3.2 Platzrunde und Landebewertung (M, ★★)
* Auf dem Boden eingezeichnete oder nur auf der Karte gezeigte Platzrunde: Gegenanflug, Queranflug, Endanflug mit Sollhöhen
* Bewertung der Landung: Aufsetzpunkt, Sinkrate, Fahrt, Ausrollstrecke, Seitenwindkorrektur
* „Landefeld voraus“ bei der Außenlandung genauer: Hindernisse (Stromleitung, Bäume am Feldrand)

### 3.3 Rückholung nach Außenlandung (S, ★)
Augenzwinkernd: Rückholzeit (Entfernung durch Straßenfahrt), Kosten in „Kästen Bier“, Statistik über die Saison. Gibt der Außenlandung ein Gewicht, ohne zu strafen.

### 3.4 Lebendiger Flugplatz (M bis L, ★★)
Sim-Foren wünschen sich animiertes Startpersonal. Flügelhalter, Seilrückholfahrzeug an der Winde, Schleppflugzeug landet und rollt zurück, Wartende schieben ihre Flugzeuge vor. Rein optisch, macht den Start am Boden aber viel glaubwürdiger.

### 3.5 Landung im Schlepp (S, ★)
Condor hat auf Wunsch von Fluglehrern ergänzt, dass man im Schlepp zum Platz zurück und sogar gemeinsam landen kann. Bei uns: Schleppflugzeug bricht ab und fliegt zurück, wenn das Wetter schlecht wird oder es gewünscht ist.

---

## 4. Wetter und Atmosphäre

Vieles aus `RECHERCHE_WETTER.md` ist umgesetzt (Temp, Straßen, Schauer, Konvergenz, Welle). Was noch fehlt:

### 4.1 Seewindfront (M, ★★)
Laut Recherche ein klassischer Konvergenztyp: kalte Meeresluft schiebt sich wie eine flache Kaltfront landeinwärts, meist 7 bis 15 km/h, an ihr steigt es auf langen Strecken fast geradeaus, dahinter stirbt die Thermik. Die Karte hat keine Küste, aber ein großer See am Kartenrand oder eine „Küste“ an einer Kartenseite würde reichen. Spannend für die Heimkehr: die Front wandert über den Heimatplatz.

### 4.2 Tagesende (S bis M, ★★)
* Abendthermik: schwächer, aber großflächig ruhig steigend über Wäldern und Seen (Umkehrthermik)
* Sonnenuntergang mit Dämmerung, danach Landepflicht (im Wettbewerb gibt es eine letzte Landezeit)
* Lichtstimmung am Abend (warme Farben sind teilweise da)

### 4.3 Wechselnde Tage (M, ★★)
* Cirrusschirm zieht im Tagesverlauf auf und schaltet die Thermik regional ab
* Front zieht am Nachmittag durch (Rückseitenwetter am nächsten Tag in der Wettbewerbsserie)
* Wetterbericht im Stil eines Segelflugwetters (Karte mit Thermikstärke je Stunde), aus dem eigenen Wettermodell erzeugt

### 4.4 Feinere Thermik (M, ★★)
* Hausbart am Platz, Thermik über Städten und Abrissen an Waldkanten bevorzugt
* Felder wechseln über den Tag (frisch gepflügt gegen grün)
* Blasenthermik bei schwachen Tagen: Steigen kommt in Schüben

### 4.5 Sicht und Dunst (S, ★)
Dunstschicht unter der Inversion, darüber klare Sicht: ein starker optischer Hinweis auf die Inversionshöhe, und die große Karte profitiert von Fernsicht.

---

## 5. Instrumente, Avionik, Cockpit

### 5.1 FLARM und Kollisionen (M, ★★★)
FLARM sendet die eigene Position und rechnet aus Position, Geschwindigkeit und Kurvenflug voraus, ob es eng wird. Gewarnt wird in drei Stufen (ältere Geräte: weniger als 18, 13 und 8 Sekunden bis zum möglichen Zusammenstoß), mit LED-Kreis für die Richtung und Piepton. Kein Kollisionskurs, keine Warnung, auch wenn jemand nahe ist.
* Anzeige im Cockpit und im HUD, Ton
* **Kollisionen** zwischen Flugzeugen (heute fliegen alle durcheinander durch): im Mehrspieler einstellbar „aus / nur Warnung / Zusammenstoß“
* Die KI weicht FLARM-Warnungen aus und kreist im Pulk in dieselbe Richtung (Richtung übernimmt sie schon)

### 5.2 Bordrechner nach Art von LXNAV (M, ★★)
Heute gibt es Endanflugzeile, Sollfahrt, Windschätzung und Thermikassistent. Ausbau:
* Endanflug mit Pfeilen („Chevrons“, je Pfeil 5 % über oder unter dem Gleitpfad), Sicherheitshöhe einstellbar
* Punkt auf der Karte, ab dem man bei aktuellem MacCready und bei MC 0 im Endanflug ist
* Thermikassistent mit Punkten nach Steigstärke (größer = stärker), wie bei LXNAV
* Seiten zum Umschalten: Karte, Aufgabe, Thermik, Statistik
* Netto- und Relativvario (Steigen, das man nach dem Eindrehen hätte) umschaltbar

### 5.3 Flugschreiber und Analyse (S bis M, ★★)
* Speichern im echten IGC-Format, damit SeeYou, WeGlide-Viewer oder XCSoar die Flüge anzeigen. Wichtig: deutlich als Simulatorflug kennzeichnen (Herstellerkennung, Kommentar), damit niemand sie versehentlich als echte Flüge einreicht
* Wiederholung eines Fluges in 3D mit Zeitraffer und frei wählbarer Kamera
* **Geisterflug**: eigene Bestzeit oder der Mehrspieler-Sieger fliegt als halbdurchsichtiges Flugzeug mit (Daten sind schon da)

### 5.4 3D-Cockpit (L, ★★)
Echte Instrumente im Panel (Fahrtmesser, Vario, Höhenmesser, Kompass, Bordrechner), Hebel bewegen sich. Voraussetzung für VR, schön für Bildschirmfotos.

### 5.5 Funk (M, ★)
Kurze Positionsmeldungen der KI und der Mitspieler („Delta Echo, Queranflug 27“), Startmeldungen. Im Mehrspieler als Schnellnachrichten mit Taste: „Bart bei mir, 2 Meter“, „Gehe in die Platzrunde“.

---

## 6. Aufgaben und Navigation

### 6.1 Luftraum (M, ★★)
Kontrollzonen um einen Verkehrsflughafen, Beschränkungsgebiete mit Höhenbändern. Auf der Karte eingezeichnet, Warnung vor dem Einflug, im Wettbewerb Strafpunkte. Macht Streckenplanung interessanter, weil man nicht mehr überall hin kann. (Die BGA hat 2025 kleine Verletzungen ohne Strafe gestellt; für das Spiel lieber gestaffelt.)

### 6.2 Wendepunkte mit Sektoren (S, ★)
Neben Zylindern auch FAI-Sektoren (90-Grad-Viertelkreis) und „Schlüssellöcher“, wie in älteren Ausschreibungen.

### 6.3 Ziel als Kreis (S, ★)
Zielzylinder statt Ziellinie mit Mindesthöhe, weil viele Wettbewerbe das aus Sicherheitsgründen so machen.

---

## 7. Wettbewerb und Wertung

### 7.1 Index für gemischte Felder (S, ★★)
Clubklasse gegen Rennklasse ist heute unfair. Ein Index (Geschwindigkeit geteilt durch Flugzeugfaktor) wie im Club- und Vereinswettbewerb gleicht aus. Wichtig für den Mehrspieler.

### 7.2 Grand-Prix-Modus (M, ★★)
Das FAI-Format SGP (aktuell Regelversion 13.1): kurze Aufgaben, gemeinsamer Start, gewertet nach Platz (je geschlagenem Teilnehmer ein Punkt, Bonus für den Schnellsten). Leicht verständlich und perfekt für den LAN-Abend mit acht Leuten.

### 7.3 Freie Streckenwertung wie OLC/WeGlide (M, ★★)
WeGlide „Free“: Punkte je km für die längste Strecke mit bis zu sechs Schenkeln, dazu Bonus für das größte FAI-Dreieck (0,3 je km) oder Hin-und-Rück (0,2 je km). Der Algorithmus sucht die Wendepunkte nachträglich im Flugweg. Gibt dem freien Flug eine Bestenliste und passt zu den Abzeichen (10.1).

### 7.4 Aufgabeneditor (M, ★★)
Auf der großen Karte Punkte anklicken, Typ wählen (Racing, AAT mit Radien, Mindestzeit), Länge sehen, speichern, im Mehrspieler an alle verteilen. Dazu „Aufgabe des Tages“: der Rechner schlägt aus dem Wetterbericht eine passende Länge vor, wie ein Sportleiter.

### 7.5 Startverfahren nach FAI 2025 (S bis M, ★)
Neu seit 2025: Startzylinder mit PEV-Start (der Pilot meldet Zeitpunkt, Ort und Höhe selbst per Knopf). Als zusätzliche Startart neben der Linie.

### 7.6 Wettbewerbsserie ausbauen (M, ★★)
Heute gibt es eine Gesamtwertung über Tage. Ausbau: eine „Woche“ mit sieben Wettertagen, Ruhetage bei schlechtem Wetter, Siegerehrung, Rangliste je Tag, KI-Gegner mit Vorgeschichte (wer gestern gewonnen hat, fliegt heute aggressiver).

---

## 8. Mehrspieler

### 8.1 Mitspieler fliegt das Schleppflugzeug (L, ★★★)
Wird in Sim-Foren als Lücke genannt. Ein Spieler steuert den Schlepper (einfaches Motorflugmodell, Gas, Ruder), der andere hängt dran. Das Seil-Modell ist schon da; nötig sind ein steuerbarer Schlepper und die Synchronisierung des Seils.

### 8.2 Doppelsitzer geteilt (L, ★★)
Condor 3 kann zwei Spieler in einem Doppelsitzer über das Netz: Fluglehrer und Schüler, Steuer übergeben per Taste. Interessant für einen Verein oder um jemandem das Fliegen zu zeigen.

### 8.3 Beitreten während des Flugs, Wiederverbinden (M, ★★)
Heute nur in der Lobby. Später einsteigen (Start am Boden mit neuem Startplatz) und nach Verbindungsabbruch wieder an dieselbe Stelle.

### 8.4 Internet statt nur LAN (S, ★★)
Über ein privates Netz wie Tailscale funktioniert das LAN-Spiel auch übers Internet, ohne Router-Freigaben: Mitspieler tritt deinem Tailnet bei, gibt deine Tailscale-Adresse ein. Nur die automatische Spielsuche geht dort nicht (Broadcast). Code: höchstens ein Hinweis im LIESMICH und ein Feld „zuletzt benutzte Adressen“.

### 8.5 Teamflug (M, ★)
Zweierteam mit gemeinsamer Wertung, Anzeige wo der Partner ist und wie es bei ihm steigt („Leader und Wingman“).

### 8.6 Zuschauer und Siegerehrung (S bis M, ★)
Zuschauerplatz ohne eigenes Flugzeug (z. B. für den Beamer), Ergebnisse als Tabelle speichern, Bildschirmfoto der Siegerehrung.

---

## 9. Lernen und Training

### 9.1 Flugschule mit Lektionen (L, ★★)
Die BGA empfiehlt: Übung kurz erklären, dann am Simulator fliegen, an jeder Stelle in der Luft beginnen und sofort wiederholen. Ihre Übungsnummern passen als Gerüst: Fahrt halten, Kurven, Langsamflug und Abriss, Trudeln, Platzrunde (normal, zu tief, falsch eingeteilt), Seilriss, Außenlandung, Thermikzentrieren.
* Jede Lektion mit Startsituation, Ziel, Bewertung und Tipp
* Fluglehrer-Kommentare als Text (später Sprache)
* Fortschritt gespeichert, später als Teil der Karriere

### 9.2 Szenarien (M, ★★)
„Kniffelige Situationen“ zum Wiederholen: tief über unlandbarem Gelände, Endanflug mit Gegenwind, Gewitter zwischen dir und dem Platz, Welle mit Rotor. Mit Bestenliste.

### 9.3 Besser erklären (S, ★)
* Thermikanzeige auch als „Erklärmodus“ im Rennen gegen die KI (abschaltbar, nicht gewertet)
* Nach dem Flug: „Hier hast du 300 m verschenkt“ (die Auswertung kennt Bärte und Gleitstrecken schon)

---

## 10. Motivation und Karriere

### 10.1 Leistungsabzeichen (M, ★★★)
Die echten FAI-Abzeichen als Fortschritt: Silber C (fünf Stunden Flugdauer, 50 km Strecke, 1000 m Höhengewinn), Gold C (300 km, 3000 m), Diamanten (300 km Zielstrecke, 500 km, 5000 m Höhengewinn, das letzte nur in der Welle). Die 100-km-Karte und die Welle machen das möglich. Prüfung automatisch aus dem Flugschreiber, Urkunde zum Ansehen.

### 10.2 Laufbahn (L, ★★)
Flugschüler, Alleinflug, Streckenflug, erster Wettbewerb. Flugzeuge und Aufgaben werden freigeschaltet. Saisonkalender mit zufälligen Wettertagen.

### 10.3 Erfolge und Statistik (S, ★)
Gesamtflugzeit, Kilometer, Außenlandungen, längster Flug, höchster Flug, „Bart mit über 5 m/s“, „Ohne Kreisen 50 km an der Straße“.

---

## 11. Grafik, Welt, Leistung

### 11.1 Grafikstufen (S bis M, ★★★)
Wichtig für Windows-Laptops: Regler für Sichtweite (Detailstufe des Geländes, Waldradius, Wolkenradius), Schattenqualität, Kantenglättung, Auflösungsskalierung (FSR in Godot), Bildrate begrenzen. Ein Leistungstest im Menü schlägt die Stufe vor.

### 11.2 Landschaft lebendiger (M bis L, ★★)
* Straßen, Autobahn, Bahnlinien, Flüsse als sichtbare Linien (Navigation nach Sicht!)
* Dörfer mit mehr Häusern, Kirchturm, Windräder (auch als Orientierung)
* Jahreszeiten: Frühjahr grün und gelb (Raps), Hochsommer abgeerntete Felder (bessere Thermik)

### 11.3 Echte Landschaft (XL, ★★)
Höhendaten (z. B. SRTM, frei verfügbar) einer echten Gegend einlesen, etwa rund um den eigenen Verein. Flugplätze und Orte von Hand. Großer Aufwand, aber ein starkes Erlebnis.

### 11.4 Wolken (L, ★★)
Volumetrische Wolken mit Godots Nebel-Volumen oder einem Raymarching-Shader: weichere Ränder, Wolkenschatten im Gegenlicht, Durchfliegen der Basis mit Sichtverlust.

### 11.5 Ton (S bis M, ★★)
Schleppmotor und Windengeräusch, Seil schlägt beim Ausklinken, Fahrwerk rumpelt beim Ein- und Ausfahren, Aufsetzen und Ausrollen, Regen auf der Haube, Abrissschütteln, FLARM-Piepen. Alles mit dem vorhandenen Tongenerator machbar.

---

## 12. Technik und Pflege

* **Fortsetzen**: laufenden Flug speichern und später weiterfliegen (lange Aufgaben dauern Stunden) (M, ★★)
* **Englische Übersetzung**, falls Mitspieler kein Deutsch sprechen (M, ★)
* **Absturzbericht**: bei einem Fehler Protokoll in den Spielordner schreiben, damit du ihn mir schicken kannst (S, ★★)
* **Automatischer Windows-Test** ist ohne Windows-Rechner nicht möglich; nach deinem ersten Test eine kleine Prüfliste im LIESMICH (S, ★)
* **Dedizierter Server** auf einem Kleinrechner: technisch möglich (Godot läuft ohne Grafik), mit 12 KI-Flugzeugen aber knapp. Eher nicht (★)

---

## 13. Schnelle Kleinigkeiten (je höchstens S)

* Radbremse auf eigene Taste
* Taste für „Kamera auf den nächsten Mitspieler“ statt alle durchzuschalten
* Kleine Karte zoombar (heute nur die große)
* Wendepunkt-Ansage per Ton (Zylinder erreicht)
* Kompassrose im HUD
* Uhrzeit des Sonnenuntergangs im Briefing
* Bei Bruch: kurze Erklärung, was zum Bruch geführt hat (Fahrt, Sinkrate, Querlage zum Zeitpunkt)
* Mehrspieler-Lobby: zuletzt benutzte Host-Adressen merken
* Startfenster-Countdown als großer Ton fünf Sekunden vor Öffnung

---

## 14. Vorschlag für eine Reihenfolge

1. **Fürs nächste Testen mit Freunden:** Grafikstufen (11.1), Joystick (1.1), Index (7.1), Tailscale-Hinweis (8.4), Absturzbericht (12)
2. **Mehrspieler aufwerten:** FLARM und Kollisionen (5.1), Grand Prix (7.2), Aufgabeneditor (7.4)
3. **Langzeitmotivation:** Abzeichen (10.1), freie Wertung (7.3), Geisterflug (5.3)
4. **Realismus und Lernen:** Seilriss-Übungen (3.1), Trudeln (2.1), Flugschule (9.1), Luftraum (6.1)
5. **Großprojekte, wenn Lust da ist:** Mitspieler-Schlepper (8.1), Doppelsitzer (8.2), 3D-Cockpit (5.4), echte Landschaft (11.3)

---

## Quellen

* Condor 3: [FAI Virtual Gliding: Condor 3, A New Horizon](https://www.virtualgliding.fai.org/news/condor-3-a-new-horizon-for-virtual-gliding-enthusiasts), [Condor 3: Two Months of Virtual Soaring Evolution](https://www.virtualgliding.fai.org/news/condor-3-two-months-of-virtual-soaring-evolution), [BGA: Condor responds to instructor feedback](https://members.gliding.co.uk/?p=70793), [Bringing the ASK 13 to Life in Condor 3](https://virtualgliding.fai.org/news/bringing-the-ask-13-to-life-in-condor-3), [Flight training in Condor](https://www.condorsoaring.com/learning/), [Flyaway Simulation: best glider simulator](https://flyawaysimulation.com/ask/answers/best-flight-simulator-glider-flying/)
* Wünsche der Sim-Szene: [MSFS-Forum: Thermals, Up & Downdrafts](https://forums.flightsimulator.com/t/thermals-up-downdrafts-realism-update-needed/377306/51), [MSFS-Forum: Glider, sailplane, soaring, please!](https://forums.flightsimulator.com/t/glider-sailplane-soaring-please/135815/373), [FlightGear: Improving Glider Realism](https://wiki.flightgear.org/Improving_Glider_Realism)
* FLARM: [SKYbrary: FLARM](https://skybrary.aero/articles/flarm-flight-alarm), [Wikipedia: FLARM](https://en.wikipedia.org/wiki/FLARM), [BGA: Lookout supported by technology](https://members.gliding.co.uk/bga-safety-management/lookout/), [LXNAV LX90xx Handbuch](https://www.manualslib.com/manual/952522/Lxnav-Lx90xx.html?page=62)
* Bordrechner: [LXNAV LX90xx/80xx Handbuch](https://gliding.lxnav.com/wp-content/uploads/manuals/lx90xx-80xxUserManualEnglishVer900rev56.pdf), [LX9000 Handbuch (manualslib)](https://www.manualslib.com/manual/817817/Lxnav-Lx9000.html?page=69), [LXNAV Firmware-Änderungen](https://gliding.lxnav.com/downloads/lxxxxx-firmware/?changelog)
* Wettbewerbsregeln: [FAI Sporting Code 3 Annex A 2025](https://fai.org/sites/default/files/document/file/sc3a_2025.pdf), [IGC-Bericht zu Annex A 2025](https://fai.org/sites/default/files/10.2.2.a_2025_sc3d_annex_a_report.pdf), [BGA Organisers Briefing Notes 2025](https://www.gliding.co.uk/wp-content/uploads/sites/3/2022/10/2025-Organisers-Briefing-Notes-V1.0.pdf), [SGP Rules v13.1](https://cia.fai.org/sites/default/files/document/file/SGP%2BRules%2Bv13.1.pdf), [Wikipedia: Grand Prix gliding](https://en.wikipedia.org/wiki/Grand_Prix_gliding), [Virtual SGP Rules](https://www.virtualgliding.fai.org/s/Virtual-SGP-Rules-v10.pdf)
* Online-Wertung: [WeGlide: Free](https://docs.weglide.org/contests/international/free.html), [Wikipedia: Online Contest](https://en.wikipedia.org/wiki/Online_Contest_(gliding)), [SAC: Internet Contests 2025-26](https://old.sac.ca/index.php/en/news-2017/from-sac/333-how-internet-contests-and-awards-work-in-2025-26-canada)
* Ausbildung und Notverfahren: [BGA: Using Gliding Simulators (Okt. 2025)](https://members.gliding.co.uk/wp-content/uploads/sites/3/2025/10/J-Using_Gliding_Simulators-Oct-2025.pdf), [BGA: Simulators in Gliding Training](https://members.gliding.co.uk/instructors/instructor-resources/using-simulators-in-gliding-training/), [BGA Instructor Reference Cards](https://members.gliding.co.uk/wp-content/uploads/sites/3/2017/11/BGAInstructorReferencecards_v0.7.pdf), [FAA Glider Flying Handbook Kap. 8](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/glider_handbook/gfh_chapter_8.pdf), [Winch Launch Safety (Rochester)](https://www.pas.rochester.edu/~cline/FLSC/winchsafety.shtml), [BGA Aerotowing](https://www.gliding.co.uk/wp-content/uploads/sites/3/2025/10/11b-Aerotowing.pdf)
* Seewind: [Gliding Australia: Sea breeze, friend or foe](https://magazine.glidingaustralia.org/features/sea-breeze-our-friend-or-our-foe), [FAA Glider Flying Handbook Kap. 9](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/glider_handbook/gfh_chapter_9.pdf), [Sailplane & Gliding: Exploiting opposing airmasses](https://www.gliding.co.uk/wp-content/uploads/2014/10/febmar02exploitingopposingairmasses.pdf)
* Godot: [Controllers, gamepads, and joysticks (Godot 4.7)](https://docs.godotengine.org/en/4.7/tutorials/inputs/controllers_gamepads_joysticks.html)

Hinweis zu den Zahlen: Abzeichenbedingungen habe ich aus dem Gedächtnis zusammengefasst und nicht gegen den aktuellen Sporting Code geprüft; vor der Umsetzung nachschlagen. Die FLARM-Warnzeiten stammen aus älteren Handbüchern.
