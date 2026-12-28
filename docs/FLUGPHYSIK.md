# Flugphysik, Wetter und KI: Modell und Annahmen

Dieses Dokument beschreibt, was der Simulator rechnet und welche Vereinfachungen bewusst getroffen wurden. Ziel ist ein nachvollziehbares Fluggefühl, kein Ingenieurswerkzeug.

Code: `scripts/physics/` (Flugmodell, Polare, Atmosphäre, Flugzeugdaten), `scripts/weather/` (Wetter, Thermik, Hang), `scripts/ai/` (Autopilot, KI-Pilot).

## 1. Koordinaten und Zustand

* Welt: Godot-Achsen, **-Z = Norden, +X = Osten, +Y = oben**. Kurs 0° = Nord, 90° = Ost.
* Körperachsen (Godot): -Z = vorn, +Y = oben, +X = rechter Flügel.
* Zustand: Position, Geschwindigkeit über Grund (Welt), Lage als orthonormale Basis, Drehraten in Luftfahrtkonvention p (Rollen rechts), q (Nicken hoch), r (Gieren rechts).
* Die Luftbewegung (Wind, Thermik, Hang, Turbulenz) kommt über eine Funktion `air_velocity(pos)` von außen. Die anströmende Luft ist `v_a = v - v_luft`. Damit wirken Wind, Aufwind und Böen automatisch richtig auf Anstellwinkel, Fahrt und Bahn.

Das Flugmodell (`FlightModel`) ist eine reine Rechenklasse ohne Bezug zum Szenenbaum. Darstellung, Eingabe und KI lesen und schreiben nur Kommandos und Zustand.

## 2. Atmosphäre

ISA-Troposphäre: `rho(h) = 1,225 · (1 - 2,25577e-5 · h)^4,25588`.
Angezeigte Fahrt: `IAS = TAS · sqrt(rho / rho0)`. Die Polare und alle Fahrtvorgaben sind auf IAS bezogen, so bleiben sie in jeder Höhe gültig.

## 3. Anströmung

Aus der Anströmung im Körpersystem (u nach vorn, v nach rechts, w nach unten):

* Anstellwinkel `alpha = atan2(w, u)` (bezogen auf die Rumpfachse)
* Schiebewinkel `beta = asin(v / V)`
* Staudruck `q = ½ · rho · V²`

## 4. Kräfte

| Kraft | Richtung | Betrag |
|---|---|---|
| Auftrieb | senkrecht zur Anströmung und zur Flügelachse | `q · S · CL` |
| Widerstand | entgegen der Anströmung | `q · S · CD` |
| Seitenkraft | quer, aus dem Schiebewinkel | `q · S · CYβ · β` |
| Gewicht | senkrecht nach unten | `m · g` |

### Auftrieb mit Strömungsabriss

* linear: `CL_lin = CLα · (alpha - alpha0) + ΔCL_Klappe - Bremsklappe · ΔCL_BK`
* begrenzt auf `CLmax(Klappe, Bremsklappe)` bzw. `CL_min`
* oberhalb des Abrisswinkels blendet eine weiche Stufe (Sigmoid, Breite etwa 1°) auf einen abgelösten Verlauf über: zunächst etwa 75 % von CLmax, mit wachsendem Anstellwinkel in die "ebene Platte" `1,1 · sin(2α)`.
* Der Abrissgrad (0 bis 1) verringert die Ruderwirksamkeit, erzeugt ein kopflastiges Moment (Nase fällt) und ein Rollmoment, das bei Gierrate einen Flügel abkippen lässt (Ansatz zum Trudeln).

### Widerstand (die Polare)

```
CD = cd0(Klappe) + k_p · (CL - CL_opt(Klappe))²      Profilwiderstand
   + CL² / (π · e · Λ)                              induzierter Widerstand
   + Bremsklappe · ΔCD_BK                           Bremsklappen
   + Abrissgrad · (1,3 · sin²α + 0,02)              abgelöste Strömung
   + 0,35 · β²                                      Schiebeflug
```

Die Wölbklappen verschieben den Bereich geringsten Profilwiderstands (`CL_opt`): negative Stellungen sind bei kleinem CL (schnell) günstig, positive bei großem CL (langsam, Kreisen). Die Hüllkurve über alle Stellungen ist besser als jede einzelne, genau das macht die Klappenwahl taktisch wertvoll.

### Wölbklappen des Leistungsflugzeugs (15 m)

| Stufe | ΔCL | CL_opt | cd0 | CLmax | Ausschlag |
|---|---|---|---|---|---|
| -2 | -0,20 | 0,22 | 0,0079 | 1,30 | -6° |
| -1 | -0,10 | 0,40 | 0,0080 | 1,42 | -3° |
| 0 | 0 | 0,60 | 0,0082 | 1,52 | 0° |
| +1 | +0,12 | 0,85 | 0,0086 | 1,62 | +5° |
| +2 | +0,24 | 1,05 | 0,0092 | 1,72 | +10° |
| L | +0,45 | 1,30 | 0,0175 | 1,95 | +32° |

Masse 400 kg, Flügelfläche 10,5 m², Spannweite 15 m, Streckung 21,4, Oswald-Faktor 0,92, `k_p = 0,010`.

Ergebnis (Polare, Meereshöhe, beste Klappe): beste Gleitzahl etwa 43 bei rund 105 km/h, geringstes Sinken etwa 0,6 m/s bei rund 80 km/h, bei 200 km/h etwa 2,4 m/s. Bremsklappen voll: Gleitzahl etwa 9.

Die Clubklasse (360 kg, 12,4 m², keine Klappen) erreicht etwa 34 und fliegt sich langsamer und gutmütiger.

## 5. Momente und Drehbewegung

Klassische Derivativ-Darstellung mit dimensionslosen Drehraten `p̂ = p·b/2V`, `q̂ = q·c/2V`, `r̂ = r·b/2V` (für die Dämpfungsterme wird V nach unten auf 12 m/s begrenzt).

* **Nicken:** `Cm = Cm0 + Cmα·α + Cmδe·(δe + Trimm) + Cmq·q̂ + Klappenmoment - 0,08·Abriss + Cm_a·(dV/dt)/g`. Statisch stabil (`Cmα = -0,8`). `Cm0` ist so gewählt, dass bei neutralem Höhenruder CL = 0,55 getrimmt ist. **Das Höhenruder stellt also im Wesentlichen den Anstellwinkel und damit die Fahrt ein**, wie beim echten Flugzeug.
* **Phygoide:** Die langsame Bahnschwingung (Fahrt gegen Höhe, Periode etwa 20 s) ist bei Segelflugzeugen wegen der hohen Gleitzahl nur sehr schwach gedämpft; im vereinfachten Modell schaukelte sie sich über Minuten sogar auf. Ein kleiner Zusatzterm `Cm_a = 0,09` (Nicken gegen die Bahnbeschleunigung) dämpft sie: Eine Störung klingt in zwei bis drei Schwingungen ab. Das ist eine bewusste Vereinfachung zugunsten der Spielbarkeit; die Kurzzeitdynamik bleibt unverändert.
* **Rollen:** `Cl = Clβ·β + Clp·p̂ + Clr(CL)·r̂ + Clδa·δa + Abrissanteil`. V-Form (Clβ < 0), Rolldämpfung, leichte Übersteuerungstendenz im Kreis (Außenflügel schneller).
* **Gieren:** `Cn = Cnβ·β + Cnr·r̂ + Cnp(CL)·p̂ + Cnδr·δr + Cnδa(CL)·δa`. Windfahnenstabilität, Gierdämpfung und **negatives Wendemoment** von Querruder und Rollrate. Ohne Seitenruder schiebt das Flugzeug beim Einleiten einer Kurve, der Faden im HUD zeigt es.
* Eulergleichungen mit diagonalem Trägheitstensor inklusive Kreiselterme.

Höhenruderwirksamkeit `Cmδe = 0,35` je Vollausschlag (bis 12/2026: 0,16, das war etwa ein Drittel eines echten Ruders; im 45°-Kreis brauchte man dadurch rund 90 % Ausschlag). Jetzt braucht der Kreis etwa 0,4 Ausschlag mehr als der Geradeausflug, vor allem wegen der Nickdämpfung durch die Drehung (`Cmq·q̂`) und des höheren Auftriebs für das Lastvielfache. **Kreisflug-Assistent** (abschaltbar): gibt genau diesen Zusatz aus der Querlage dazu, bezogen auf die getrimmte Fahrt (nicht die aktuelle, sonst schaukelt sich die Fahrt auf). Freihändig hält der Kreis damit die getrimmte Fahrt bis 35° Querlage auf etwa ±3 km/h.

Seitenruder-Assistent (abschaltbar): berechnet aus denselben Derivativen den Ausschlag, der das negative Wendemoment und die Gierdämpfung aufhebt, plus eine Rückführung des Schiebewinkels. Er wirkt wie ein Pilot mit guten Füßen, und zwar voll, solange Querruder gegeben wird, und nur zu einem Viertel bei losgelassenem Knüppel. Ein vollständig koordinierendes Seitenruder würde die Spiralstabilität aus der V-Form aufheben, das Flugzeug ginge ohne Eingabe in eine Steilspirale (getestet). Eigene Pedaleingaben haben Vorrang.

* **Austrimmen (Taste T):** Die Trimmung wird aus der geflogenen Fahrt gerechnet (`trim_for_ias`), nicht aus der Knüppelstellung. Im Kreis gibt der Kreisflug-Assistent den Zug für die Querlage dazu; ohne Assistent übernimmt die Trimmung auch diesen Anteil, höchstens bis kurz vor den Abriss.
* **Höhenruder per Taste:** Der Ausschlag nimmt oberhalb von 130 km/h mit der Fahrt ab, wie die Knüppelkraft in echt zunimmt. Joystick und Maus sind davon nicht betroffen.

### Eigenstarter

Standschub 1.500 N, 18 N weniger je m/s Fahrt, Steigen gut 4 m/s bei 92 km/h. Ausfahren 11 s, Anlassen 3 s, Einfahren samt Nachlauf rund 20 s, Ausfahren nur unter 158 km/h. Ausgefahrener Mast mit stehendem Propeller: Widerstandszuschlag 0,028, Gleitzahl etwa 19 statt 48. Anlassen in der Luft: 16 % Fehlzündung mit neuem Versuch, 4 % springt gar nicht an (abschaltbar). Kraftstoff 8 l für gut 20 Minuten.

## 6. Integration und numerische Stabilität

* Feste Physikrate 120 Hz (`physics_ticks_per_second`), unabhängig von der Bildrate. Ruckelfreie Darstellung durch Godots Physik-Interpolation.
* `FlightModel.step(dt)` teilt jeden Schritt in Unterschritte von höchstens 1/120 s. Zeitraffer (2x/4x) bleibt so stabil.
* Semi-implizites Euler-Verfahren: erst Drehraten, dann Geschwindigkeit, dann Position und Lage (Quaternion-Update über Achse/Winkel, anschließend Orthonormalisierung).
* Absicherungen: Drehraten auf 4 rad/s begrenzt, Geschwindigkeit auf 150 m/s, NaN-Erkennung mit Rücksprung auf den letzten gültigen Zustand. Strukturversagen bei mehr als 135 % VNE oder mehr als 8,3 g.
* Ruder bewegen sich mit endlicher Geschwindigkeit (Höhen-/Querruder 4/s, Seitenruder 3/s, Bremsklappen 0,7/s, Wölbklappen 1,5 Stufen/s) und sind deshalb sichtbar animiert.

## 7. Boden

Die Geländehöhe wird exakt auf den Dreiecken des Gelände-Meshes interpoliert. Aufsetzen ist eine Landung, wenn Sinken < 4 m/s, Querneigung < 25° und Fahrt < 180 km/h; sonst Bruch. Das Sinken zählt gegen das Gelände: bergauf kommt der Boden entgegen (`ground_rate`). Flügelspitzen, Nase und Leitwerk werden gegen das Gelände geprüft; ein schleifender Randbogen bei Landefahrt und kleiner Querlage gilt nicht als Bruch. Am Boden: Rollreibung, Radbremse gekoppelt an die Bremsklappen, Seitenführung durch das Rad, Rumpf und Flügel folgen der Geländeneigung. Abheben ist möglich, wenn der Auftrieb das Gewicht übersteigt.

### Abfanghilfe (Tastatur und Maus)

Eine Taste kennt nur ganz oder gar nicht. Als roher Knüppel hebt sie die Nase in einer Sekunde um rund 14 Grad, das Flugzeug steigt weg und fällt danach durch. Im Landeanflug (Rad oder Klappen draußen, unter 15 m, mit Klappen unter 25 m, sinkend, kein Motor, kein Seil, wenig Querlage) steuert die Taste deshalb die Krümmung der Flugbahn: Ziehen rundet sie mit bis zu 0,5 g ab (bei steilem Anflug 0,8 g), bis nur noch wenig Sinken übrig ist, nie ins Steigen. Losgelassen bleibt unter 7 m die Nase stehen, nicht die Bahn: Die Fahrt lässt nach, das Sinken nimmt zu, der Pilot muss selbst nachziehen. Der Anstellwinkel bleibt unter dem Schütteln. Wer mit eingefahrenen Klappen und Fahrtreserve nach dem Abrunden weiterzieht, startet durch und bekommt den gewöhnlichen Knüppel zurück; unter 3 m nur, wenn er in diesem Anflug Klappen oder Rad eingefahren hat. Umgesetzt in `PlayerController._flare`, abschaltbar.

Nach dem Aufsetzen (`FlightModel.rollout`) entfällt das Anstellen, das beim Startlauf das Abheben erleichtert. Vorher sprang das Flugzeug bei schneller Landung wieder hoch.

## 8. Variometer und Energie

* **TE-Variometer** (Total-Energie): `d/dt (h + V²/2g)` mit V als wahre Fahrt gegenüber der Luft, geglättet (Zeitkonstante 0,6 s). Ziehen und Drücken erzeugen deshalb keine "Knüppelthermik", nur echte Luftbewegung und Widerstand verändern die Anzeige.
* **Netto:** TE-Steigen plus Eigensinken laut Polare, also die Vertikalbewegung der Luftmasse.
* **MacCready-Sollfahrt:** maximiert `V / (Sinken(V) - Netto + MC)` über alle Fahrten und Klappenstufen. Das HUD zeigt Sollfahrt und empfohlene Klappe.
* Energieerhaltung ist ein Test: Ein Hochziehen aus 200 km/h setzt 75 bis 100 % der idealen Energie `(v1² - v2²)/2g` in Höhe um.

## 9. Wetter und Thermik

**Wetter** (`Weather`): Windrichtung und -stärke (mit leichter Zunahme mit der Höhe), Thermikstärke, Wolkenbasis, Bewölkungsgrad, Anteil Blauthermik, Tageszeit. Die thermische Aktivität folgt dem Tagesgang (Beginn ab 9 Uhr, voll von etwa 12:30 bis 16 Uhr, abklingend bis 20 Uhr); die Basis steigt im Tagesverlauf. Voreinstellungen: schwach, guter Tag, Rekordtag, Blauthermik, windig mit Hangaufwind.

**Thermiksäule** (`Thermal`):

* Lebenszyklus: Aufbau (15 % der Lebensdauer), Plateau, Zerfall. Lebensdauer 12 bis 27 Minuten.
* Horizontales Profil mit Radius R (wächst mit der Höhe):
  `w(r) = W · ( exp(-r²/R²) - 0,18 · exp(-(r/R - 1,8)² / 0,35) )`, also kräftiger Kern, abnehmender Rand, leichter Abwindring.
* Vertikal: schwach in den untersten 120 m, voll bis knapp unter die Basis, darüber nichts (Blauthermik endet 120 bis 350 m tiefer).
* Die Säule neigt sich mit dem Wind (Versatz wächst mit der Höhe), und die ganze Thermik zieht mit der Luftmasse (90 % des Winds in halber Basishöhe). Wer kreist, driftet also mit dem Bart, muss aber in größerer Höhe windaufwärts korrigieren. Der Fuß der Säule folgt beim Wandern dem Gelände darunter. Ein Test misst den Versatz an der Luft selbst (Ort des stärksten Steigens), nicht nur an der gespeicherten Mitte: Aufwind und Wolke wandern genau um den Windversatz, quer zum Wind nicht.
* Die Wolke entsteht, wenn die Thermik reif ist, und lebt nach ihrem Ende noch einige Minuten weiter. So gibt es tragende Wolken, zerfallende Wolken ohne Aufwind und Blauthermik ohne Wolke.
* Auslösung bevorzugt auf trockenen, sonnigen Flächen (Südhänge, Kuppen, rund um Flugplätze), kaum über Wasser oder dichtem Wald.

**Wettermodell** (`Weather`, seit 12/2026): Jede Lage ist ein vereinfachter Morgen-Temp mit Gradient bis zur Inversion, Inversionshöhe und Temperatursprung, Gradient darüber, Tiefst- und Höchsttemperatur und Taupunkt. Die Bodentemperatur folgt einem Sinus (Tiefst 6 Uhr, Höchst 15 Uhr). Die Thermikobergrenze ist die Höhe, in der die trockenadiabatisch steigende Luft (9,8 K/km, 1 K Überhitzung) die Umgebungstemperatur erreicht; an der Inversion dringt sie nur bei genügend Überschuss durch. Kondensationsniveau = 125 m je Kelvin Spreizung. Liegt es unter der Obergrenze, gibt es Quellwolken mit dieser Basis, sonst Blauthermik. Die Aktivität folgt der Schichtmächtigkeit und dem Sonnenstand; das typische Kernsteigen skaliert mit der dritten Wurzel der Schichtdicke (wie w*). Die Wolkenoberkante wird feuchtadiabatisch (6 K/km) bestimmt; werden die Wolken über 2500 m mächtig, gibt es Überentwicklung und gegebenenfalls Schauer. „Neuer Wettertag“ variiert Höchsttemperatur, Taupunkt, Inversion und Wind.

**Bartprofil** (12/2026): Kern 210 bis 390 m Radius (seit 28.12. 1,5-mal so breit wie vorher, Konstante `ThermalField.WIDTH`), wachsend mit der Schichthöhe; nach oben gut doppelt so breit. Nutzbar, also mit Steigen im Kreis, sind an einem guten Tag im Mittel etwa 410 m Durchmesser in 250 m Höhe, 530 m in 600 m und 630 m in 1000 m. Profil `0,8·exp(-r²) + 0,2·exp(-r²/4,84) - 0,15·exp(-(r-2,6)²/0,5)`: Kern, breiter Saum bis gut 2 R, Abwindring. Senkrecht unten schwächer, obere Hälfte je Bart verschieden (Wolkenbärte 0,85 bis 1,3, Blauthermik 0,6 bis 1,0); kurz unter großen Wolken Wolkensog. Windscherung reißt schwache Bärte ab (dann ohne Wolke). Das Sinken zwischen den Bärten folgt aus dem Massenstrom der Bärte. Wolkenschatten anderer Wolken schwächen Auslösung und Steigen.

**Wolkenstraßen:** bei 5 bis 12 m/s Wind und wenig Drehung; Bärte reihen sich auf Achsen längs zum Wind, Abstand etwa dreimal die Schichthöhe, unter den Achsen schwaches durchgehendes Steigen, dazwischen Sinken. **Schauer:** Regenabwind bis 3,5 m/s unter der Wolke, Böenfront mit etwa 6 m/s Ausbreitung, Aufwind an der Front und Ausfluss am Boden. **Konvergenzlinie:** schmales Aufwindband (Halbwertsbreite etwa 400 m) mit Wolkenreihe, beidseits zuströmender Bodenwind, wandert mit gut 4 km/h. **Leewellen** (`WaveField`): lineare Theorie gefangener Wellen, `w ∝ Σ h'(x - s·u)·sin(k·s)·exp(-s/L)` mit λ = 2πU/N (N = 0,011/s), Gelände über 2 km geglättet, auf 3,5 m/s normiert; ab Kammhöhe bis über 8 km, darunter Rotor mit starken Böen.

**Hangaufwind:** Luft, die am Hang hinaufgeführt wird: `w = u_Wind · ∇h`, ausgewertet etwas windabwärts vor dem Flugzeug und mit der Höhe abklingend. Die Abklinghöhe richtet sich nach der Hanghöhe im Umkreis von 1,5 km (`Terrain.relief_at`, 38 % davon, 15 bis 480 m): Ein niedriger Hügel trägt nur knapp über der Kante, ein hoher Kamm mehrere hundert Meter. Lee-Seiten erzeugen Abwind (60 %).

**Hangflugstrecke** (`Task.build_ridge_task`): Für Windrichtungen von 190° bis 325° wird die Luvflanke der Bergkette gesucht. Von einem steilen Startpunkt aus wird sie Schnitt für Schnitt (alle 500 m quer zum Wind) verfolgt, jeweils höchstens 450 m vom vorigen Punkt entfernt. So entsteht eine zusammenhängende Kante statt einzelner Hänge. Gewertet wird die Neigung der Flanke über 18 km; Lücken kosten, Kämme über 1450 m scheiden aus, und Stellen ohne flaches Vorland zum Außenlanden zählen nur halb. Die Aufgabe übernimmt die beste Windrichtung.

**Tagesverlauf** (`Weather._vary_course`): Etwa jeden dritten bis vierten ruhigen Tag zieht nachmittags hohe Bewölkung auf und dämpft die Einstrahlung. Labile Tage beendet manchmal eine Kaltfront, die Lage „Kaltfront“ immer. Die Front ist eine Linie, die mit 8 m/s (29 km/h) nach Südosten zieht. Davor dämpft ihr Schirm die Thermik, direkt dahinter bleiben rund 8 % übrig, ab etwa 18 km dahinter setzt sie in der Kaltluft wieder ein. Der Wind dreht hinter ihr um 55 Grad nach rechts und wird 30 % stärker. **Vereinfacht:** Temperatur und Basis springen an der Front nicht.

**Mücken und Nässe** (`WingSoil`, `FlightModel.soil`): Beides wirkt als Mehrwiderstand auf den Profilwiderstand (bis 42 % durch Mücken, 55 % durch Wasser) und als Verlust an Höchstauftrieb (5 und 20 %), jeweils mal dem Laminaranteil des Profils. Die Ka 8 und die ASK 13 merken davon wenig. Bei Überflügen und in der Flugschule ist es abgeschaltet.

**Sonstiges:** großräumiges leichtes Sinken zwischen den Bärten, leichte Turbulenz (3D-Rauschen), in Bärten stärker.

## 10. KI-Piloten

Alle KI-Flugzeuge benutzen **dasselbe Flugmodell und dieselbe Luft** wie der Spieler. Sie fliegen über einen Autopiloten, der nur die normalen Ruder bewegt:

* **Autopilot** (`Autopilot`): Querneigungsregler (PI-D), Fahrtregler mit Vorsteuerung des nötigen Anstellwinkels aus Querneigung und Sollfahrt, Bahnwinkeldämpfung, Überziehschutz, Seitenruder über die Koordinationsfunktion, Abfangbogen für die Landung.
* **Taktik** (`AIPilot`): Wolkenwahl nach sichtbarer Größe und Richtung, Pulkerkennung (kreisende Flugzeuge), Sollfahrt nach MacCready mit eigenem Netto-Variometer, Klappenwahl nach Polare, Endanflugrechnung, Geländevorschau, Landung auf dem nächsten erreichbaren Flugplatz oder Außenlandung auf ebener, freier Fläche.
* **Kreisen:** Beim Einflug fliegt die KI geradeaus weiter, bis das Steigen nachlässt, und kreist dann um den Ort des Maximums. Die Kreisbahn wird mit einer L1-Lenkung (Park, Deyst, How 2004) um die geschätzte Bartmitte geführt. Die Mitte wird einmal pro Vollkreis per Regression des Steigens über die Kreisposition nachgeschoben.
* **Hangflug:** Auf der Hangflugstrecke folgt die KI der Kante mit Vorhaltewinkel gegen den Querwind. Ist sie hoch über dem Hang, rückt sie näher an die Flanke, ist sie tief, hält sie mehr Abstand nach Luv. Sie fliegt nach Steigen ohne Thermik-MacCready und kreist am Hang nur oberhalb von 550 m. Den Geländeabstand prüft sie entlang des Wegs über Grund, umgekehrt wird immer in den Wind. Unter 250 m ohne Steigen landet sie im Vorland. Vor dem Abflug fliegt sie auf der Kante hin und her.
* **Rennen:** Abflug unter der Höchsthöhe, Ziel über eine Anflugstrecke, die die Startlinie in Flugrichtung kreuzt. In der Gebietsaufgabe plant die KI je Gebiet die Tiefe so, dass sie knapp nach der Mindestzeit ankommt. Wasserballast an kräftigen Tagen, Ablassen bei schwacher Thermik oder in Bodennähe. Wolkenstraßen und Konvergenzlinien in Zielrichtung werden genutzt, Schauer umflogen. In der Welle hält sie gegen den Wind vor und pendelt im Steigband. Außenlandefelder wählt sie nach Bewuchs, Gefälle und Umgebung.
* **Gelände beim Kreisen:** Ragt Gelände in den Kreis (Ring um gut den doppelten Kurvenradius), beginnt die KI keinen Kreis bzw. bricht ihn ab.
* **Lufträume** (`AirspaceGuide`): Die KI führt ihren Zielpunkt um gesperrte Lufträume herum oder bleibt unter deren Untergrenze und setzt überschüssige Höhe in Fahrt um. Am Hang und in der Welle beachtet sie das nicht. Gerät sie sehr tief, geht eine sichere Landung vor. Der Spieler bekommt im Rennen je Einflug ohne Freigabe fünf Minuten Strafzeit.
* **Vereinfachung:** Zusätzlich "erfühlt" die KI die Kernlage mit einer vom Können abhängigen Ungenauigkeit (Anfänger bis etwa 40 m Fehler, Profis wenige Meter). Das ersetzt die Erfahrung eines echten Piloten, der nicht nur das Variometer, sondern auch Böen, Flügelanheben und Geräusche nutzt. Die Physik bleibt dabei unverändert.
* **Charaktere:** Konservativ (niedriger MC, große Sicherheitshöhe, steigt bis zur Basis), Thermikprofi (genaues Zentrieren, passt MC an die erflogenen Steigwerte an), Wettbewerbspilot (hoher MC, schnell, verlässt schwache Bärte früh, startet früh), Anfänger (verrauschte Wahrnehmung, falsche Wolkenwahl, vergisst Klappen, ungleichmäßige Fahrt).

## 10a. Flugauswertung

`FlightReview` rechnet aus der eigenen Aufzeichnung (ein Wert je Sekunde), wo Zeit verloren ging:

* **Energiehöhe** statt Höhe: Sie wird aus dem energiekompensierten Variometer aufsummiert. Hochziehen beim Einkreisen zählt deshalb nicht als Steigen.
* **Bärte:** Zeit bis zum Zentrieren, schwache Bärte und zu langes Bleiben, gemessen am mittleren Steigen des Tages.
* **Vorflug:** Vergleich mit der MacCready-Fahrt, mit einer Polare je geflogener Masse (Wasserballast).
* **Umweg:** Mehrstrecke in Flugzeit, dazu die Zeit, um die dabei verlorene Höhe wieder zu erkurbeln.
* **Nicht gewertet:** Start, Motorlauf, Bremsklappen und die letzten 300 m Höhe vor dem Aufsetzen.

Die Sekunden sind Schätzwerte: Sie sagen, welcher Fehler am teuersten war, nicht genau, wie schnell der Flug hätte sein können.

## 11. Automatische Tests

`godot --headless --path . -s tests/run_tests.gd` prüft unter anderem: Polarwerte beider Typen, Klappenwirkung, MacCready-Sollfahrt, Übereinstimmung von Flugmodell und Polare im stationären Gleitflug, Stabilität ohne Steuereingabe (10 Minuten ruhige Luft, 5 Minuten böige Thermikluft mit Assistent), Strömungsabriss und Erholung, Bremsklappen, Energiekosten im Kreis und koordinierte Kurve, Energieumwandlung beim Hochziehen, Wind, Unabhängigkeit vom Zeitschritt, Robustheit gegen zufällige Eingaben, Thermikprofil, Steigen der KI im Bart, Hangaufwind in Luv und Lee, Gelände und Flugplätze, Landung, KI-Streckenflug, dazu seit 12/2026 Wettermodell, Wolkenstraßen, Schauer, Konvergenz, Leewellen, Ballast, Windschätzung, Renn- und Gebietsaufgabenwertung, Feldbewertung und Flugstatistik, außerdem Trimmtaste, Navigation, Eigenstarter, Überflug mit Landung und Tiefflugstrecken (rund 600 Prüfungen, alles auf einmal mit `tests/run_all.sh`).

`tools/sim_race.gd` simuliert ein komplettes Rennen nur mit KI und ohne Grafik, `tools/test_outlanding.gd` lässt die KI an zufälligen Orten außenlanden.

## Schleppflugzeug und Seil (F-Schlepp)

`TowPlane` ist eine Punktmasse (900 kg, 15 m²) mit Schub, Widerstand, Auftrieb, Gewicht und Seilkraft. Längsneigung und Querlage steuert der Schlepppilot, die Nase dreht sich in die Anströmung.

* **Luft:** derselbe `air_sampler` wie beim Segler (Thermik, Abwind, Turbulenz, Welle, Wind mit Bodengradient), abgetastet am Ort des Schleppers. Er trifft eine Luftmasse deshalb eine Seillänge (rund 1,4 s) früher.
* **Schub:** 3100 N im Stand, 27 N weniger je m/s, mit der Luftdichte. Der Motor läuft im Steigflug voll, der Pilot hält mit dem Höhenruder die Fahrt; das Steigen (3 bis 4 m/s in ruhiger Luft) ergibt sich aus dem Kraftüberschuss.
* **Ablauf:** Seil mit wenig Gas straffen, Startlauf mit Rollreibung, ab 94 km/h ziehen, abheben bei rund 100 km/h **Fahrt durch die Luft** (Gegenwind verkürzt die Rollstrecke), auf etwa 2 m Höhe Fahrt aufholen, dann steigen.
* **Seil:** Feder mit Dämpfung, zieht an beiden Enden gleich stark. `Launch.force` rechnet den Schlepper in jedem Teilschritt des Seglers mit (`TowPlane.advance`), damit das auch im Zeitraffer stabil bleibt. Zieht der Segler das Heck nach oben, senkt sich die Nase des Schleppers.
* **Vereinfachungen:** keine Rolldrehung durch Böen, keine Propellereffekte. Im Mehrspieler wird der Schlepper fremder Segler nur dargestellt, seine Lage ist aus dem Segler abgeleitet.

Prüfen: `test_tow_takeoff` und `test_tow_air_mass`, Verlauf mit `TRACE=0 tools/sim_launch.gd -- tow 1 wind 75`.
