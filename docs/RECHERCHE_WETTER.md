# Segelflugwetter, Streckenflug, Wettbewerb: Recherche und Vorschläge für den Sim

Stand: 10.12.2026. Grundlage sind Lehrmaterial (FAA Glider Flying Handbook, BGA, DHV, KIT), Fachartikel (NASA/Allen 2006, Wolken-Lebenszyklus-Studien, EUMETSAT zu Wolkenstraßen), das FAI-Regelwerk Sektion 3 und Diskussionen in der Simulator-Szene. Quellen stehen am Ende. Wo Quellen sich widersprechen oder ich eine Zahl nicht im Original prüfen konnte, steht das dabei.

---

## Teil 1: Wissensstand

### 1. Tagesgang und Wolkenbasis

* **Thermikbeginn:** Die Sonne heizt den Boden, die bodennahe Luft muss die *Auslösetemperatur* erreichen, damit sie aus eigenem Auftrieb bis zum Kondensationsniveau steigt. Nutzbar für Segelflug wird es, wenn die Konvektionsschicht etwa 1000 m über Grund reicht. Die Schicht wächst im Tagesverlauf, entsprechend steigt die Basis bis zum Nachmittag.
* **Basis aus der Spreizung:** Faustformel (Henning): Basis über Grund ≈ 125 m × (Temperatur − Taupunkt). Der DHV rechnet mit 120 m; beide nennen sie eine Näherung. Beispiel: 25 °C bei 10 °C Taupunkt ergibt rund 1900 m.
* **Gute Tage:** Ab etwa 8 K Spreizung (also rund 1000 m Basis) wird Streckenflug interessant.
* **Blauthermik:** Ist die Luft zu trocken, liegt das Kondensationsniveau über der Obergrenze der Thermik (Inversion); dann gibt es Aufwind ohne Wolken. Typisch bei kräftigem Hochdruck (laut DHV deutlich über 1022 hPa).
* **Inversion als Deckel:** Eine Sperrschicht stoppt die Thermik oft abrupt und turbulent. Kräftige Bärte schießen einige Dekameter bis Hektometer hinein. Die Inversion verhindert auch Überentwicklung.
* **Stärkeklassen:** DHV: schwach bis 1 m/s, mittel 1 bis 3, stark 3 bis 5 m/s. US-Wetterdienst (NWS): sehr gut ab 4 m/s, gut 2 bis 4, mäßig 1 bis 2, schwach darunter. Meteoblue nennt 1,5 m/s als Untergrenze und 2 m/s als gut.

### 2. Aufbau eines Barts

* **Skalierung:** Die Wissenschaft beschreibt Thermik mit zwei Größen: der Höhe der Konvektionsschicht *zi* und der konvektiven Geschwindigkeit *w\** (Deardorff, typisch um 1 bis 3 m/s).
* **Vertikales Profil (Allen 2006, NASA):** Steigen nimmt vom Boden schnell zu, erreicht sein Maximum etwa bei 0,25 bis 0,4 *zi* und wird zur Obergrenze hin schwächer, oberhalb von 0,9 *zi* ist es null. Als Formel zitiert: w ∝ w\* · (z/zi)^(1/3) · (1 − 1,1 z/zi). (Die Formel stammt aus einer Sekundärquelle, im Original von Allen nicht geprüft.)
* **Durchmesser wächst mit der Höhe**, die Bärte werden oben breiter und schwächer. NASA-Messung: bis rund 570 m Durchmesser bei 3,7 km Schichthöhe.
* **Abstand der Bärte** skaliert ebenfalls mit *zi* (Allen: Anzahl ≈ 1,2 · Fläche / (zi · Durchmesser)). Tiefe Basis heißt viele kleine, dichte Bärte; hohe Basis heißt wenige, große, weit auseinander.
* **Abwindring und Massenerhaltung:** Am Rand jedes Barts sinkt Luft, und zwischen den Bärten sinkt die Luftmasse insgesamt so viel, wie in den Bärten aufsteigt.
* **Blase oder Säule:** Echte Thermik liegt dazwischen. Wer die Blase verliert, findet direkt darunter oft nichts mehr.
* **Neigung:** Windscherung neigt den Bart; schwache Bärte neigen sich stärker als kräftige. Starke Scherung zerreißt Thermik und begrenzt ihre Höhe; schon schwache Scherung stört.

### 3. Wolken lesen

* **Lebensdauer:** Ein durchschnittlicher Cumulus lebt rund 20 Minuten (eine Studie), neuere Arbeiten sagen „meist unter einer Stunde“. Phasen: wachsend, reif, zerfallend; aktive Wolken bestehen oft aus mehreren Schüben. Die Wolke lebt nach dem Ende ihres Barts noch weiter (das bildet der Sim schon ab).
* **Wolkensog:** Unter der Basis nimmt das Steigen zu, am stärksten unter hohen Quellwolken.
* **Wolkenstraßen:** Gegenläufige Walzen in der Grenzschicht, Wolken über den aufsteigenden Ästen. Voraussetzungen: labile Schicht unter einer Inversion in etwa 1,5 bis 2 km, Wind um 5 bis 8 m/s am Boden, mit der Höhe zunehmend, Richtung kaum drehend. Ausrichtung meist bis 10°, höchstens 30° von der Windrichtung. Abstand der Straßen etwa das Dreifache der Inversionshöhe. Bei wenig Wind gibt es Zellen statt Straßen. Für Segelflieger heißt das: lange Strecken geradeaus im Steigen, zwischen den Straßen Sinken.
* **Überentwicklung und Ausbreitung:** Wenn Quellwolken sich zu einer geschlossenen Decke ausbreiten, schaltet das die Thermik ab (der NWS gibt dafür eine eigene „Überentwicklungszeit“ an). Frühe Cumulus am Morgen und Pileus-Kappen deuten darauf hin. Nicht-konvektive Wolken (Cirrus, Schichtwolken) beschatten den Boden und schwächen die Thermik darunter.
* **Schauer und Gewitter:** Unter Regen und Fallstreifen (Virga) liegen kräftige Abwinde; der Regen-Abwind breitet sich am Boden als Böenfront aus, mit plötzlichem Wind- und Richtungswechsel. Schauer sind 5 bis 10 km breit und dauern an einem Ort 1 bis 20 Minuten. Der Wolkensog ist unter Cumulonimbus am stärksten. Die FAA empfiehlt 20 nm Abstand zu schweren Gewittern.

### 4. Gelände und Wind

* **Sonnenhänge:** Je nach Sonnenstand: morgens Osthänge, mittags Südhänge, abends Westhänge.
* **Luv und Lee:** Ein windiger Sonnenhang schlägt einen schattigen Leehang. Leethermik ist oft turbulent. Am Hang trägt die Luvseite, im Lee sinkt die Luft.
* **Leewellen:** Brauchen Wind möglichst quer zum Kamm (innerhalb 30°), mit der Höhe zunehmend, dazu stabile Schichtung. Die Primärwelle ist die stärkste, die folgenden werden schwächer. Bei stärkerem Wind sind die Wellen länger und flacher. Linsenwolken (Lenticularis) markieren die Wellenberge, darunter liegt der Rotor mit starker bis extremer Turbulenz. Steigen von mehreren m/s ist üblich, glatt und weit über die Thermik hinaus.
* **Konvergenz und Seewindfront:** Wo zwei Luftmassen aufeinandertreffen, entsteht ein schmales Band mit Aufwind, oft als Cumuluslinie in sonst klarer Luft sichtbar. Die Seewindfront wandert im Tagesverlauf landeinwärts. Laut Szene simuliert das bisher praktisch kein Programm.

### 5. Großwetterlagen

* **Hochdruck mit Kaltluft in der Höhe** labilisiert die Luft; die Thermik kann dann bis Sonnenuntergang anhalten.
* **Rückseitenwetter** (hinter der Kaltfront) ist labil, die Thermik kann kräftig sein, wechselt aber ständig zwischen Sonne, Quellwolken und Schauern.
* **Spätherbst und Winter** bringen in Mitteleuropa kaum Thermik.

### 6. Taktik im Streckenflug

* **MacCready:** Bei bekanntem mittleren Steigen gibt es genau eine optimale Vorfluggeschwindigkeit. Wer vorsichtig fliegt, wählt einen kleineren Wert und kommt höher an.
* **Delfinflug:** Im Steigen langsamer, im Sinken schneller, ohne zu kreisen; der Sollfahrtgeber sagt „ziehen“ oder „drücken“, oft als Ton.
* **Instrumente:** Ein TE-Variometer zeigt die Energieänderung (Fahrt und Höhe zusammen). Das Netto-Variometer zieht das Eigensinken des Flugzeugs ab und zeigt damit die Luftbewegung.
* **Wasserballast:** Mehr Gewicht verschiebt die Polare zu höherer Fahrt; die beste Gleitzahl bleibt gleich, nur ihre Geschwindigkeit steigt. Der Preis ist höheres Mindestsinken und schlechteres Steigen. An starken Tagen lohnt es sich (alte Faustregel: ab etwa 2 m/s), bei schwacher Thermik wird abgelassen. Ablassen geht nur einmal, und ein Trainer meint, die meisten halten ihr Wasser zu lange.
* **Gebirge:** Dort fliegt man oft nach Sollhöhe statt nach Sollfahrt: immer genug Höhe, um das nächste Außenlandefeld oder die Talquerung zu erreichen. Lee kostet zusätzlich Höhe, bei Wind umso mehr.
* **Außenlandung (BGA):** Ein bestimmtes Feld wählen bis etwa 450 m über Grund (1500 ft), fest entschieden ab etwa 300 m (1000 ft). Geprüft wird nach Größe, Neigung, Oberfläche, Umgebung, Tieren und Wind. Kein Gefälle in Landerichtung; gegen den Wind landen. Die Platzrunde fliegt man luvseitig neben dem Feld, mit halb bis zwei Drittel Bremsklappen.

### 7. Wettbewerb (FAI Sektion 3)

* **Racing Task:** feste Wendepunkte (so wie heute im Sim).
* **Assigned Area Task (AAT):** Statt Punkten gibt es Gebiete in fester Reihenfolge und eine Mindestaufgabenzeit. Wie tief man in jedes Gebiet fliegt, entscheidet man selbst nach dem Wetter. Diese Form wird heute sehr häufig geflogen.
* **Start:** Linie oder Zylinder, das Startfenster öffnet per Funk. **Ziel:** Linie oder Zielring mit Mindesthöhe; national wird Unterschreiten mit Punktabzug bestraft.
* **Wertung:** Punkte relativ zur Geschwindigkeit des Tagessiegers.

### 8. Was Simulator-Piloten vermissen

* Zusammenhang Thermik und Wolke, Blauthermik, Wellen; Konvergenz modelliert fast niemand.
* Einstellbarer Realismus (einfach bis realistisch), einstellbare Thermikgröße und -stärke.
* Abschaltbare Hilfsanzeigen für Thermik und Hang erleichtern Anfängern den Einstieg (gibt es jetzt mit Taste H).
* Nach dem Ausstieg aus dem Bart fehlt im Sim das Gefühl für die Windrichtung, weil die Sinneseindrücke von draußen fehlen.

---

## Teil 2: Wo der Sim heute steht

Schon gut abgebildet: Lebenszyklus von Bart und Wolke, Wolke lebt nach, Blauthermik-Anteil, Windversatz und Neigung, Auslösung nach Gelände (Südhänge, Kuppen, Flugplätze, kein Wasser), Hangaufwind mit Leeabwind, TE- und Netto-Variometer, MacCready-Sollfahrt, Tagesgang mit steigender Basis, Hangflugstrecke.

Lücken im Vergleich zur Recherche:

* Wetter kommt aus fünf festen Voreinstellungen, nicht aus Temperatur, Taupunkt und Inversion.
* Das Steigen ist bis knapp unter die Basis voll, statt im unteren Drittel am stärksten zu sein.
* Das Sinken zwischen den Bärten ist ein fester Wert (0,12 m/s), nicht aus der Massenerhaltung abgeleitet.
* Es gibt keine Wolkenstraßen, keine Überentwicklung, keine Schauer, keine Abschattung. Die Einstellung „Wolkenschatten“ existiert, wird aber nirgends verwendet.
* Die Thermikauslösung kennt nur Südhänge, keinen Sonnenstand.
* Es gibt keine Wellen und keine Konvergenzen.
* Es gibt keinen Wasserballast, keinen Endanflugrechner und keinen Sollfahrtton.
* Es gibt nur Racing Tasks, keine AAT.

---

## Teil 3: Vorschläge

**Stand 11.12.2026: alle Vorschläge A1 bis D3 sind umgesetzt** (Details in README und FLUGPHYSIK.md). Bekannte Grenze: Der Sim rechnet mit deutlich weniger, dafür größeren Bärten als die Natur, deshalb liegt an normalen Tagen nur ein kleiner Teil der Fläche im Wolkenschatten.

Aufwand: **S** = wenige Stunden, **M** = ein Tag, **L** = mehrere Tage. Nutzen aus Sicht „überzeugendes Thermik- und Streckenfluggefühl“.

### A. Wetter und Atmosphäre

| Nr. | Vorschlag | Was sich ändert | Nutzen | Aufwand |
|---|---|---|---|---|
| A1 | **Wetter aus Temperatur, Taupunkt und Inversion** | Jede Wetterlage wird durch Bodentemperatur im Tagesgang, Taupunkt, Inversionshöhe und Wind beschrieben. Daraus folgen Basis (125 m je Kelvin Spreizung), Thermikbeginn (Auslösetemperatur), Obergrenze, Blauthermik von selbst (Kondensationsniveau über der Inversion) und Stärke. Die bisherigen fünf Lagen bleiben als Ausgangswerte. | hoch: Wetter wird erklärbar und vielfältig, Basis und Thermik passen physikalisch zusammen | M bis L |
| A2 | **Bartprofil nach Allen** | Steigen am stärksten im unteren Drittel, zur Basis schwächer; Durchmesser und Abstand nach Schichthöhe; Sinken zwischen den Bärten aus der Massenerhaltung. | mittel bis hoch: realistischeres Gefühl („oben wird's zäh“), Taktik mit Höhenband | M (KI muss nachjustiert werden) |
| A3 | **Wolkenstraßen** | Bei passendem Wind (5 bis 10 m/s, wenig Drehung) ordnen sich Bärte und Wolken in Reihen längs zum Wind, Abstand etwa dreimal die Basishöhe, dazwischen Sinken. Die KI lernt, Straßen zu nutzen. | hoch: ganz neues taktisches Element, langes Geradeausfliegen im Steigen | M |
| A4 | **Überentwicklung, Abschattung, Schauer** | Neue Lage „labil“: Quellwolken wachsen am Nachmittag, breiten sich aus und schalten die Thermik im Schatten ab. Einzelne werden zu Schauern mit Abwind und einer Böenfront, die sich am Boden ausbreitet. Dazu echte Wolkenschatten (optisch und als schwächere Auslösung). | hoch: Tagesplanung und Gefahrenerkennung, sieht auch gut aus | L (Schatten allein: S bis M) |
| A5 | **Windscherung** | Mit der Höhe drehender oder zunehmender Wind; schwache Bärte neigen sich stärker und reißen bei starker Scherung ab. | mittel | S |
| A6 | **Hangthermik nach Sonnenstand** | Die Auslösung richtet sich nach der Sonne: morgens Osthänge, mittags Südhänge, abends Westhänge; Hänge im Schatten lösen schwächer aus. | mittel, billig | S |
| A7 | **Turbulenz im Lee** | Leeseiten bekommen neben dem Abwind auch spürbare Böigkeit. | klein bis mittel | S |
| A8 | **Leewellen und Rotor** | Neue Lage „Föhn/Welle“: Wellenfeld hinter der Bergkette (Primärwelle am stärksten), Linsenwolken als Zeichen, Rotor mit starker Turbulenz darunter. Steigen glatt bis weit über die Thermik. | sehr hoch, neue Flugart; laut Szene ein Alleinstellungsmerkmal | L |
| A9 | **Konvergenzlinie** | Ein schmales Aufwindband mit Cumuluslinie, das im Tagesverlauf wandert (etwa als Seewind von einem großen See). | mittel bis hoch, selten in Sims | M |
| A10 | **Wolkensog** | Unter großen Wolken nimmt das Steigen kurz unter der Basis zu. Wer in die Wolke steigt, bekommt eine Warnung und verliert die Sicht. | klein bis mittel | S |
| A11 | **Variation innerhalb einer Lage** | Jeder Flugtag würfelt Werte um die Lage herum (Basis ± einige hundert Meter, Stärke, Wind). Kein Tag gleicht dem anderen. | mittel, billig | S |

### B. Flugzeug, Instrumente, Taktik

| Nr. | Vorschlag | Was sich ändert | Nutzen | Aufwand |
|---|---|---|---|---|
| B1 | **Wasserballast** | Im Menü tanken, per Taste ablassen (dauert einige Minuten, nur einmal). Die Polare verschiebt sich nach der Flächenbelastung. Die KI startet an starken Tagen voll und lässt bei schwacher Thermik ab. | hoch: echte Entscheidung vor und während des Flugs | M |
| B2 | **Endanflugrechner** | HUD zeigt die benötigte Höhe bis zum Ziel bzw. die Ankunftshöhe über dem Ziel, mit MacCready und Wind. | hoch, wichtigstes Instrument im Wettbewerb | S |
| B3 | **Sollfahrtton und Netto-Ton** | Im Vorflug sagt der Vario-Ton „schneller“ oder „langsamer“ (wie ein Sollfahrtgeber), im Kreis wie bisher das Steigen. Umschaltung automatisch nach Kreisen/Geradeaus. | mittel bis hoch für Delfinflug | S |
| B4 | **Thermikassistent** | Ein kleiner Kreis im HUD zeigt, wo im letzten Vollkreis das Steigen am stärksten war (wie bei modernen Bordrechnern), ganz ohne die Thermik selbst zu verraten. | hoch als ehrliche Lernhilfe | S |
| B5 | **Windschätzung wie im Bordrechner** | Der angezeigte Wind wird aus der eigenen Kreisdrift geschätzt (mit Verzögerung und Fehler), statt exakt bekannt zu sein. Optional, als Realismus-Stufe. | klein bis mittel | S |

### C. Aufgaben und Wettbewerb

| Nr. | Vorschlag | Was sich ändert | Nutzen | Aufwand |
|---|---|---|---|---|
| C1 | **Gebietsaufgabe (AAT)** | Gebiete statt Punkte, Mindestzeit; man entscheidet selbst, wie weit man in jedes Gebiet fliegt. Die KI plant nach Wetter und Restzeit. | hoch, die häufigste Wettbewerbsform | M bis L |
| C2 | **Start und Ziel nach Regel** | Startzylinder mit Höchsthöhe als Option, Zielring mit Mindesthöhe und Abzug bei Unterschreiten. | mittel | S |
| C3 | **Wertung nach Punkten** | Tageswertung relativ zum Sieger (Geschwindigkeit, Strecke für Außenlander), Gesamtwertung über mehrere Tage. | mittel | S |
| C4 | **Außenlandung mit Feldwahl** | Felder haben Bewuchs, Neigung und Größe; Hinweise im HUD bei etwa 450 m („Feld wählen“) und 300 m („jetzt landen“). Bewertung der Landung (Feld, Richtung zum Wind). Die KI nutzt dieselbe Logik, das behebt auch ihre Schwäche im Hügelland. | hoch für Sicherheit und Realismus | M |

### D. Lernen und Einstellbarkeit

| Nr. | Vorschlag | Was sich ändert | Nutzen | Aufwand |
|---|---|---|---|---|
| D1 | **Wetterbriefing vor dem Flug** | Eine Seite im Menü wie die Segelflugvorhersage: Thermikbeginn und -ende, Basis im Tagesgang, Steigen, Wind, Überentwicklungszeit, ein Temp-Diagramm (Temperatur und Taupunkt über der Höhe). Passt zu A1. | hoch: man plant wie echt | S bis M (mit A1) |
| D2 | **Realismus-Stufen** | Ein Regler bündelt die Hilfen: Thermikanzeige (H), Kernwahrnehmung der KI, exakter Wind, Wolkenflug-Toleranz. | mittel | S |
| D3 | **Flugauswertung** | Nach dem Flug: Barogramm, Anteil Kreisen, mittleres Steigen, Gleitzahl im Vorflug, Vergleich mit der KI. | mittel bis hoch zum Besserwerden | S bis M |

### Meine Empfehlung als Paket

1. **Fundament:** A1 + D1 (Wetter aus Temperatur und Taupunkt, mit Briefing). Fast alles Weitere baut darauf auf.
2. **Spürbar im Flug:** A2, A3, B2, B3, B4. Das macht den größten Unterschied beim Fliegen, bei überschaubarem Aufwand.
3. **Tagesdramaturgie:** A4 mit Wolkenschatten. Die Schatten allein (S bis M) kann man vorziehen.
4. **Das große neue Kapitel:** A8 Wellenflug, wenn die Grundlagen stehen.

Kleine schnelle Gewinne: A6, A11, B2, B4, C2.

---

## Quellen

* Basis und Spreizung: [DHV, Basishöhe auf die Schnelle](https://www.dhv.de/media/jahre/2025/07_wetter/Wetterwissen/DHVmagazin_Artikel/525_Basish%C3%B6he_auf_die_Schnelle.pdf), [Spektrum, Wie hoch die Wolken steigen](https://www.spektrum.de/kolumne/wie-hoch-die-wolken-steigen/1669492), [wetter-esslingen, Taupunkt](https://www.wetter-esslingen.info/Taupunkt.pdf)
* Thermik allgemein: [KIT, Thermik von A bis Z](https://www.imk-tro.kit.edu/download/Thermik_von_A_bis_Z.pdf), [DHV Thermik Teil 2](https://www.dhv.de/media/jahre/2024/07_wetter/Wetterwissen/DHVmagazin_Artikel/Thermik/07_2013_183_thermik_teil_2.pdf), [DHV Turbulenzen an der Sperrschicht](https://www.dhv.de/media/jahre/2025/07_wetter/Wetterwissen/DHVmagazin_Artikel/254_Turbulenzen_an_der_Sperrschicht.pdf), [wetter.at Auslösetemperatur](https://www.wetter.at/wetter/news-wissen/lexikon/7163410/Ausloesetemperatur)
* Bartmodell: [Allen 2006, NASA NTRS](https://ntrs.nasa.gov/citations/20060004052), [NASA Updraft-Modell (UAV)](https://ntrs.nasa.gov/api/citations/20050041655/downloads/20050041655.pdf), [AMS Deardorff velocity](https://glossary.ametsoc.org/wiki/Deardorff_velocity), [Q-Learning Soaring (Allen-Erweiterung)](https://arxiv.org/pdf/1707.05668), [ISAE Thermikmodelle](https://websites.isae-supaero.fr/IMG/pdf/report.pdf), [UBC ATSC 113 Soaring](https://eoas.ubc.ca/courses/atsc113/flying/met_concepts/02-met_concepts/02f-soaring/index.html)
* Thermikstruktur und Zentrieren: [FAA Glider Flying Handbook Kap. 10](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/glider_handbook/gfh_chapter_10.pdf), [Gliding Australia, Thermal structure](https://www.magazine.glidingaustralia.org/training/thermal-structure), [John Coutts, Clouds](https://www.pas.rochester.edu/~cline/FLSC/john_coutts_clouds.pdf)
* Wolken: [Romps u. a., Lebenszyklus Cumulus](https://www.romps.berkeley.edu/papers/pubdata/2019/lifecycle/19lifecycle.pdf), [ARM Research Highlight](https://www.arm.gov/research/highlights/1035), [Cumulus and spreadout](https://www.pas.rochester.edu/~cline/FLSC/cumulus_and_spreadout.pdf), [NWS Salt Lake City Soaring Forecast](https://www.weather.gov/slc/aviation?tab=soaring), [Meteoblue Thermikvorhersage](https://content.meteoblue.com/en/private-customers/website-help/aviation/thermal-forecast/)
* Wolkenstraßen: [Wikipedia, Horizontal convective rolls](https://en.wikipedia.org/wiki/Horizontal_convective_rolls), [EUMETSAT/CIRA Cloud Streets](https://rammb.cira.colostate.edu/wmovl/vrl/tutorials/satmanu-eumetsat/satmanu/CMs/ClStr/index.htm), [Embry-Riddle Cloud Streets](https://wx.erau.edu/faculty/mullerb/Wx365/Cloud_streets/cloud_streets.html)
* Gelände und Auslöser: [Cumbria Soaring Club, Thermals part 1](https://cumbriasoaringclub.co.uk/kb/thermals1.php), [Gliding Australia, Thermal Sources](https://magazine.glidingaustralia.org/training/thermal-sources), [Will Gadd, Thermal triggers](https://www.skynomad.com/articles/thermal_triggers.htm)
* Wellen: [Wikipedia, Lee wave](https://en.wikipedia.org/wiki/Lee_Waves), [EUMETRAIN, Physik der Leewellen](https://resources.eumetrain.org/data/4/452/print_4.htm), [DHV, Wellenritt ins Ungewisse](https://www.dhv.de/media/jahre/2024/07_wetter/Wetterwissen/DHVmagazin_Artikel/Wind/249_Wellenritt_ins_Ungewisse.pdf), [NOAA IWAWS 2020](https://www.weather.gov/media/rev/IWAWS/PDFs/Kleiner_IWAWS2020.pdf), [FAA Glider Flying Handbook Kap. 9](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/glider_handbook/gfh_chapter_9.pdf)
* Konvergenz: [Wikipedia, Lift (soaring)](https://en.wikipedia.org/wiki/Lift_(soaring)), [BGA, Exploiting opposing airmasses](https://www.gliding.co.uk/wp-content/uploads/2014/10/febmar02exploitingopposingairmasses.pdf)
* Gewitter: [Wikipedia, Cumulonimbus and aviation](https://www.wikipedia.org/wiki/Cumulonimbus_and_aviation), [UBC, Downbursts und Böenfronten](https://eoas.ubc.ca/courses/atsc113/flying/met_concepts/04-met_concepts/04b-h-Tstorm_hazards/2-downbursts-gustfronts.html)
* Großwetterlagen: [wetter.de, Rückseitenwetter](https://www.wetter.de/cms/wetterlexikon-rueckseitenwetter-2400123.html), [DHV, Fronten](https://www.dhv.de/media/jahre/2024/07_wetter/Wetterwissen/DHVmagazin_Artikel/Grundlagen/06_2011_170_fronten.pdf)
* Taktik: [FH Aachen, Einstieg in den Streckenflug](https://www.fag.fh-aachen.de/wp-content/uploads/2024/04/Einstieg_in_den_Streckenflug_Trainerarbeit_PhilippBagus__1_.pdf), [DHV, Sollfahrt](https://www.dhv.de/media/jahre/2024/02_fliegen/Lehrmaterial/Artikel/Flugtechnik/Spezialthemen/1_2015_192_sollfahrt.pdf), [streckenflug.at, Gebirgsflug](https://www.streckenflug.at/download/gebirgsflug.pdf), [Wikipedia, Speed to fly](https://en.wikipedia.com/wiki/Speed_to_fly), [Wikipedia, Variometer](https://en.wikipedia.org/wiki/Variometer)
* Ballast: [Gliding Australia, Water ballast](https://www.magazine.glidingaustralia.org/training/fly-like-a-rock-with-water-ballast), [Effects of Water Ballast](https://www.soargbsc.com/inststud/student/Documents/ballast.html)
* Außenlandung: [BGA, Out Landing](https://members.gliding.co.uk/wp-content/uploads/sites/3/2025/10/16-Out-Landing.pdf), [BGA, Field Landing Briefing](https://www.gliding.co.uk/wp-content/uploads/sites/3/2015/03/BGAFieldLdgBriefing.pdf), [CUGC Wiki, Field Landings](https://wiki.cugc.org.uk/wiki/Field_Landings)
* Wettbewerb: [FAI Sporting Code Sektion 3 (2025)](https://fai.org/sites/default/files/document/file/sc3a_2025.pdf), [Wikipedia, Gliding competition](https://en.wikipedia.org/wiki/Gliding_competition), [BGA Organisers Briefing 2025](https://www.gliding.co.uk/wp-content/uploads/sites/3/2022/10/2025-Organisers-Briefing-Notes-V1.0.pdf)
* Simulator-Szene: [FlightGear, Improving Glider Realism](https://wiki.flightgear.org/Improving_Glider_Realism), [AVSIM, Why are gliders so poorly modelled](https://www.avsim.com/forums/topic/618036-why-are-gliders-so-poorly-modelled-in-flight-simulation/page/2/), [MSFS-Forum, Thermals realism](https://forums.flightsimulator.com/t/thermals-up-downdrafts-realism-update-needed/377306)
