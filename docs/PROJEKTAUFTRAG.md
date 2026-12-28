# Projekt: Minimalistischer 3D-Segelflug-Streckensimulator

## 1. Projektvision und Ziel

Entwickle einen minimalistischen, aber spielerisch überzeugenden 3D-Segelflug-Simulator für macOS.

Der Spieler soll ein Segelflugzeug aus der Cockpitperspektive oder einer externen Verfolgerperspektive steuern und eigenständig Streckenflüge durchführen können.

Das zentrale Spielelement ist das Auffinden und Nutzen von Thermik, um Höhe zu gewinnen und möglichst effizient Strecken zurückzulegen.

In der Spielwelt sollen weitere KI-gesteuerte Segelflugzeuge unterwegs sein, mit denen der Spieler gemeinsam Thermik nutzen oder sich in Streckenflugrennen messen kann.

Der Simulator soll eine Mischung aus:
- Vereinfachter Segelflug-Simulation
- Thermik- und Wetter-Simulation
- Streckenflug
- Flugzeugsteuerung
- KI-Wettbewerb

sein.

Wichtig: Das Spiel soll kein hochrealistischer professioneller Flugsimulator werden. Es soll eine vereinfachte, aber physikalisch nachvollziehbare Simulation mit einem angenehmen Fluggefühl sein.

Das Spiel soll minimalistisch, performant und technisch überschaubar bleiben.

## 2. Technische Grundlage

Verwende bevorzugt:

- Godot 4
- GDScript
- Godot 3D Engine
- Physikberechnungen möglichst unabhängig von der grafischen Darstellung

Das Projekt muss nativ auf macOS laufen können.

Anforderungen:
- Lokale Ausführung ohne Internetverbindung.
- Eigenständig startbare Mac-Anwendung.
- Unterstützung von Tastatur und Maus.
- Modularer und gut wartbarer Code.
- Saubere Trennung zwischen Flugphysik, Wetter, Thermik, KI, Welt und Benutzeroberfläche.
- Gute Performance auch mit mehreren gleichzeitig aktiven NPC-Flugzeugen.

Verwende zunächst einfache 3D-Modelle und geometrische Formen. Aufwendige externe Assets sind nicht notwendig.

## 3. Grafik und 3D-Welt

Die Spielwelt soll eine minimalistische 3D-Umgebung sein.

### Landschaft
- Große, frei befliegbare Landschaft.
- Vereinfachte 3D-Geländegeometrie.
- Hügel, Berge, Täler und Ebenen.
- Einige erkennbare Landschaftsmerkmale zur Orientierung.
- Dezente Bodentexturen.
- Keine fotorealistischen Texturen notwendig.

### Himmel und Atmosphäre
- Großer Himmel mit atmosphärischer Farbgebung.
- Sichtbare Wolkenformationen.
- Cumuluswolken als mögliche Indikatoren für Thermik.
- Wolken sollen sich langsam bewegen und verändern.
- Dezente Nebel- und Entfernungseffekte.
- Optional ein einfacher Tageszeitenwechsel.

### Flugzeugdarstellung
- Ein minimalistisches 3D-Segelflugzeug.
- Schlanker Rumpf, lange Tragflächen und Leitwerk.
- Die Geometrie darf bewusst reduziert sein.
- Das Modell muss aerodynamisch plausibel ausgerichtet sein.
- Die Steuerflächen sollen sich sichtbar bewegen.
- Wölbklappen und Bremsklappen sollen animiert werden.
- Das eigene Flugzeug soll sich klar von NPC-Flugzeugen unterscheiden.

Auch die NPC-Flugzeuge sollen als vereinfachte 3D-Modelle dargestellt werden.

## 4. Flugzeugsteuerung und Flugphysik

Implementiere ein vereinfachtes, aber konsistentes aerodynamisches Flugmodell.

Das Flugzeug soll nicht einfach wie ein frei bewegliches Objekt gesteuert werden. Die Flugbewegung soll aus aerodynamischen Kräften und Momenten entstehen.

Berücksichtige mindestens:

### Grundlegende Flugparameter
- Fluggeschwindigkeit
- Höhe über Grund
- Steig- und Sinkrate
- Nickwinkel
- Rollwinkel
- Gierwinkel
- Flugrichtung
- Anstellwinkel
- Querneigung
- Gleitwinkel
- Luftdichte beziehungsweise vereinfachter Einfluss der Flughöhe
- Wind relativ zur Flugzeugbewegung

### Aerodynamik
Implementiere eine vereinfachte aerodynamische Berechnung mit:
- Auftrieb
- Widerstand
- Gewichtskraft
- Aerodynamischen Momenten
- Einfluss des Anstellwinkels
- Einfluss der Fluggeschwindigkeit
- Einfluss der Querneigung
- Einfluss der Steuerflächen

Verwende möglichst realistische Zusammenhänge, ohne eine vollständige CFD- oder komplexe Strömungssimulation zu benötigen.

Das Flugzeug soll:
- Beschleunigen und abbremsen können.
- Bei zu geringer Geschwindigkeit zunehmend Auftrieb verlieren.
- Bei zu hohem Anstellwinkel in einen Strömungsabriss geraten können.
- In Kurven mehr Auftrieb benötigen und entsprechend stärker sinken können.
- Auf Wind und vertikale Luftbewegungen reagieren.
- Bei richtiger Steuerung effizient gleiten können.

Die Flugphysik muss stabil und gut spielbar sein.

## 5. Steuerflächen und Flugzeugkonfiguration

Die Steuerung soll möglichst viele typische Funktionen eines Segelflugzeugs abbilden.

### Querruder
- Steuern die Rollbewegung.
- Ermöglichen koordinierte Kurven.
- Sichtbare Bewegung an den Tragflächen.

### Höhenruder
- Steuert die Nickbewegung.
- Beeinflusst den Anstellwinkel und die Fluggeschwindigkeit.
- Muss auf die Flugphysik wirken.

### Seitenruder
- Steuert die Gierbewegung.
- Ermöglicht koordinierte Kurven.
- Unterstützt die Vermeidung von Schiebeflug.

### Wölbklappen

Die Wölbklappen sollen ein wichtiges Element des Simulators sein.

Implementiere:
- Mehrere Wölbklappenstellungen.
- Eine positive und negative Wölbklappenstellung, sofern das gewählte Flugzeug dies unterstützt.
- Eine Neutralstellung.
- Sichtbare Animation der Wölbklappen.
- Einfluss auf Auftrieb und Widerstand.
- Einfluss auf die optimale Fluggeschwindigkeit.
- Einfluss auf die Geschwindigkeitspolar.

Die Wölbklappen sollen je nach Flugzustand unterschiedliche Vorteile bieten:

- Positive Stellung für langsameres Fliegen und gute Steigleistung.
- Neutrale Stellung für den normalen Reiseflug.
- Negative Stellung für schnellere Flugzustände und reduzierten Widerstand im entsprechenden Geschwindigkeitsbereich.

Die tatsächlichen aerodynamischen Auswirkungen sollen vom gewählten Flugzeugmodell abhängen.

Die Steuerung soll einfach über Tastaturbefehle möglich sein.

### Bremsklappen / Störklappen

Implementiere ausfahrbare Bremsklappen auf den Tragflächen.

Funktionen:
- Stufenloses oder gestuftes Ausfahren.
- Sichtbare Animation.
- Deutliche Erhöhung des Luftwiderstands.
- Reduktion des Gleitwinkels.
- Erhöhte Sinkrate.
- Möglichkeit, die Geschwindigkeit im Landeanflug zu kontrollieren.

Die Bremsklappen sollen sich nicht wie ein künstlicher Bremseffekt anfühlen, sondern durch zusätzlichen aerodynamischen Widerstand wirken.

Die Steuerung muss jederzeit erreichbar sein.

### Steuerung der Flugzeugfunktionen

Lege eine übersichtliche Tastenbelegung an.

Vorschlag:
- W / S: Höhenruder beziehungsweise Nicksteuerung
- A / D: Querruder beziehungsweise Rollsteuerung
- Q / E: Seitenruder
- Pfeil hoch / runter: Wölbklappenstellung verändern
- B: Bremsklappen ausfahren beziehungsweise einfahren
- Leertaste: Pause
- C: Kameraperspektive wechseln
- R: Flugzeug zurücksetzen

Die Belegung muss später frei konfigurierbar sein.

## 6. Geschwindigkeitspolar und Energiehaushalt

Implementiere eine vereinfachte Geschwindigkeitspolar für das Segelflugzeug.

Die Polar soll den Zusammenhang zwischen Fluggeschwindigkeit und Sinkrate abbilden.

Wichtig:
- Unterschiedliche Fluggeschwindigkeiten sollen unterschiedliche Sinkraten erzeugen.
- Wölbklappen sollen die Polar beeinflussen.
- Bremsklappen sollen den Widerstand deutlich erhöhen.
- Kurvenflug soll durch zusätzliche Last und Widerstand Energie kosten.
- Der Spieler soll durch die richtige Fluggeschwindigkeit seine Gleitleistung optimieren können.

Optional kann eine einfache MacCready-Funktion implementiert werden.

Diese soll eine taktische Wahl der Reisegeschwindigkeit ermöglichen, abhängig von der erwarteten Thermik.

Der Energiehaushalt muss nachvollziehbar sein:
- Geschwindigkeit kann in Höhe umgewandelt werden.
- Höhe kann in Geschwindigkeit umgewandelt werden.
- Aufwinde erhöhen die Energie beziehungsweise Flughöhe.
- Widerstand und Sinkflug reduzieren die verfügbare Energie.

## 7. Thermik-Simulation

Thermik ist das zentrale Spielelement.

Implementiere mehrere dynamische Thermikgebiete innerhalb der Spielwelt.

Jede Thermikzone besitzt:
- Position
- Radius beziehungsweise räumliche Ausdehnung
- Maximale Steigrate
- Horizontale Verteilung der Aufwindstärke
- Vertikale Ausdehnung
- Zeitliche Veränderung
- Optional eine Drift durch Wind

Die Thermik soll nicht überall gleich stark sein.

Im Zentrum befindet sich idealerweise der stärkste Aufwind. Zum Rand hin nimmt die Steigrate ab.

Das Flugzeug soll:
- Thermik erkennen können.
- In Thermik steigen.
- Durch Kreisen das Thermikzentrum finden.
- Bei schlechter Positionierung nur schwach steigen oder weiter sinken.
- Thermik verlassen und später wiederfinden können.

### Kurvenflug in der Thermik

Das Auskurbeln soll ein zentrales Spielelement sein.

Berücksichtige:
- Kreisradius
- Querneigung
- Geschwindigkeit
- Sinkrate im Kurvenflug
- Position innerhalb des Thermikkerns
- Effektive Steigrate

Der Spieler soll durch einen guten Kreisflug die durchschnittliche Steigrate maximieren können.

Die Thermik darf durch einen visuellen Effekt leicht erkennbar sein, sollte aber nicht vollständig transparent oder künstlich markiert wirken.

## 8. Wolken und Wetter

Die Wolken sollen als visuelle Orientierung für den Streckenflug dienen.

Implementiere:
- Cumuluswolken.
- Unterschiedliche Wolkengrößen.
- Wolkenbewegung mit dem Wind.
- Veränderungen der Wolken im Tagesverlauf.
- Wolken mit unterschiedlich guter Thermik.
- Wolken ohne nutzbare Thermik.
- Optional Blauthermik ohne sichtbare Wolken.

Wolken sollen häufig über oder in der Nähe von Thermikgebieten entstehen.

### Wetter
Das Wetter soll mindestens folgende Faktoren enthalten:
- Windrichtung
- Windgeschwindigkeit
- Thermikstärke
- Tageszeit
- Bewölkung

Optional:
- Abschattung durch Wolken.
- Veränderliche Wetterbedingungen.
- Unterschiedliche Wetterlagen.
- Thermik, die sich im Tagesverlauf aufbaut und abschwächt.

Die Wetterparameter sollen einen spürbaren Einfluss auf das Flugverhalten haben.

## 9. Wind und Hangaufwind

Implementiere horizontale und vertikale Luftbewegungen.

### Wind
- Windrichtung.
- Windstärke.
- Einfluss auf die Flugbahn relativ zum Boden.
- Einfluss auf die Drift der Thermik.

### Hangaufwind
Berge und Hügel sollen bei passendem Wind Aufwind erzeugen können.

Vereinfachtes Modell:
- Wind trifft auf ein Hindernis.
- An der windzugewandten Seite entsteht ein Aufwindbereich.
- Die Stärke hängt von Wind und Geländeform ab.
- Das Segelflugzeug kann den Aufwind entlang des Hangs nutzen.

Diese Funktion kann nach der ersten funktionsfähigen Thermik-Simulation ergänzt werden.

## 10. Kameraperspektiven

Implementiere mehrere Kameraperspektiven.

### Verfolgerkamera
- Kamera hinter und oberhalb des Flugzeugs.
- Flugzeug vollständig sichtbar.
- Sanfte Kamerabewegung.
- Leichte Verzögerung bei Richtungsänderungen.
- Gute Übersicht über die Umgebung.

### Cockpitkamera
- Blick aus dem Cockpit.
- Vereinfachtes Cockpit mit den wichtigsten Instrumenten.
- Sicht auf den Horizont.
- Optional sichtbare Tragflächen.

### Freie Kamera
- Kamera frei um das Flugzeug bewegen.
- Zoomfunktion.
- Geeignet zur Beobachtung von NPCs und Flugmanövern.

Ein Wechsel zwischen den Kameras muss jederzeit möglich sein.

## 11. Instrumente und Benutzeroberfläche

Die Benutzeroberfläche soll minimalistisch und aufgeräumt sein.

Wichtige Anzeigen:
- Flughöhe.
- Geschwindigkeit.
- Steig- und Sinkrate.
- Kurs.
- Querneigung.
- Anstellwinkel.
- Wölbklappenstellung.
- Bremsklappenstellung.
- Entfernung zum nächsten Wendepunkt.
- Verbleibende Strecke.
- Flugzeit.

### Variometer

Ein Variometer ist besonders wichtig.

Implementiere:
- Visuelle Steig- und Sinkanzeige.
- Anzeige von positiver und negativer Vertikalgeschwindigkeit.
- Optional akustisches Variometer.
- Unterschiedliche Tonhöhe abhängig von der Steigrate.

Der Variometersound soll ein wichtiger Bestandteil des Flugerlebnisses sein.

### Minimalistisches Cockpit

Das Cockpit soll keine überladene Instrumententafel besitzen.

Die wichtigsten Anzeigen sollen gut lesbar sein.

Optional können Instrumente als einfache analoge Anzeigen umgesetzt werden.

## 12. NPC-Segelflugzeuge und KI

Die Spielwelt soll mehrere KI-gesteuerte Segelflugzeuge enthalten.

Die NPCs sollen eigenständig fliegen und dabei die gleichen grundlegenden physikalischen Regeln wie der Spieler beachten.

Sie sollen:
- Thermik suchen.
- Thermik auskurbeln.
- Zwischen Thermikgebieten gleiten.
- Auf Wind und Wetter reagieren.
- Ihre Geschwindigkeit anpassen.
- Ihre Wölbklappen sinnvoll einsetzen.
- Bremsklappen für geeignete Flugzustände nutzen.
- Auf ihre verbleibende Höhe achten.

### Unterschiedliche NPC-Charaktere

Implementiere verschiedene Flugstile:

1. Konservativer Pilot:
   - Fliegt vorsichtig.
   - Nutzt sichere Thermik.
   - Vermeidet unnötige Risiken.

2. Erfahrener Thermikpilot:
   - Erkennt gute Thermik.
   - Optimiert seinen Kreisflug.
   - Nutzt Aufwinde effizient.

3. Aggressiver Wettbewerbspilot:
   - Fliegt schnell.
   - Akzeptiert höhere Risiken.
   - Versucht, die Konkurrenz zu überholen.

4. Anfänger:
   - Macht gelegentlich suboptimale Entscheidungen.
   - Verliert manchmal Höhe durch schlechte Flugtaktik.

Die NPCs sollen sich sichtbar unterschiedlich verhalten.

## 13. Streckenflug und Wettbewerbe

Implementiere einen Streckenflugmodus.

### Freier Streckenflug
- Große offene Welt.
- Keine feste Route.
- Spieler kann eigene Strecken fliegen.
- Thermik und Wetter entdecken.
- Zurückgelegte Distanz erfassen.

### Rennmodus
- Vorgegebene Startlinie.
- Mehrere Wendepunkte.
- Ziellinie.
- Mehrere NPC-Gegner.
- Zeitmessung.
- Anzeige des aktuellen Rangs.
- Anzeige der verbleibenden Strecke.
- Vergleich der Flugzeiten.

Die Rennen sollen taktisch sein.

Entscheidend ist nicht nur die Geschwindigkeit, sondern:
- Thermikwahl.
- Richtige Abflugentscheidung.
- Effiziente Reisegeschwindigkeit.
- Höhenmanagement.
- Wahl der Flugroute.

NPCs und Spieler sollen grundsätzlich denselben Wetter- und Thermikbedingungen ausgesetzt sein.

## 14. Spielwelt und Orientierung

Die Welt soll groß genug sein, um längere Streckenflüge zu ermöglichen.

Implementiere:
- Eine zusammenhängende 3D-Landschaft.
- Verschiedene Geländetypen.
- Berge und Hügel.
- Ebenen und Täler.
- Flugplätze als Orientierungspunkte.
- Thermikgebiete.
- Wolken.
- NPC-Flugzeuge.

### Karte

Implementiere eine einfache Navigationskarte.

Sie soll anzeigen:
- Eigene Position.
- Flugrichtung.
- Flugplatzpositionen.
- Wendepunkte.
- NPC-Flugzeuge.
- Optional bekannte Thermikgebiete.

Die Karte soll minimalistisch gestaltet sein.

## 15. Flugzeugtypen

Für den Anfang reicht ein einziges Segelflugzeug.

Es soll eine plausible, vereinfachte Leistungspolar besitzen.

Später sollen weitere Flugzeugtypen hinzukommen können.

Mögliche Unterschiede:
- Gleitzahl.
- Mindestgeschwindigkeit.
- Maximale Geschwindigkeit.
- Sinkrate.
- Thermikleistung.
- Wölbklappenbereich.
- Bremsklappenwirkung.

Die Flugzeuge sollen sich spürbar unterschiedlich fliegen.

## 16. Weitere Spielmechaniken

Folgende Funktionen können später ergänzt werden:

- Flugaufzeichnung mit Flugspur.
- Wiederholung eines Fluges.
- Ghost-Flugzeug gegen die eigene Bestzeit.
- Persönliche Rekorde.
- Statistiken über zurückgelegte Strecken.
- Außenlandungs-Challenge.
- Überlebensmodus.
- Unterschiedliche Tageszeiten.
- Verschiedene Wetterbedingungen.
- Freie Flugzeugauswahl.
- Konfigurierbare Steuerung.
- Optionales Kollisionssystem.
- Start am Flugplatz mit Schleppflugzeug oder Windenstart.

## 17. Sounddesign

Das Sounddesign soll dezent sein.

Implementiere:
- Windgeräusche.
- Dezente Fluggeräusche.
- Variometersound.
- Optional unterschiedliche Geräusche bei Steuerbewegungen.
- Keine aufdringliche Hintergrundmusik.

Der Variometersound soll besonders sorgfältig umgesetzt werden.

## 18. Entwicklungsphasen

Entwickle das Projekt schrittweise. Jede Phase soll eine tatsächlich spielbare Version liefern.

### Phase 1: 3D-Grundgerüst
- Godot-Projekt einrichten.
- 3D-Landschaft erstellen.
- Himmel und Wolken integrieren.
- Einfaches 3D-Segelflugzeug modellieren.
- Verfolgerkamera und Cockpitkamera implementieren.
- Flugzeugsteuerung erstellen.

Ergebnis: Ein Flugzeug lässt sich in einer einfachen 3D-Welt steuern.

### Phase 2: Flugphysik
- Auftrieb und Widerstand.
- Gewichtskraft.
- Geschwindigkeit und Sinkrate.
- Roll-, Nick- und Gierbewegung.
- Kurvenflug.
- Geschwindigkeitspolar.
- Stabilisierung und Strömungsabriss.

Ergebnis: Das Flugzeug fliegt nachvollziehbar und reagiert auf seine Steuerung.

### Phase 3: Flugzeugkonfiguration
- Querruder.
- Höhenruder.
- Seitenruder.
- Wölbklappen.
- Bremsklappen.
- Animierte Steuerflächen.
- Einfluss der Steuerflächen auf die Aerodynamik.

Ergebnis: Der Spieler kann das Flugzeug mit allen wesentlichen Steuerfunktionen bedienen.

### Phase 4: Thermik und Wetter
- Thermikgebiete.
- Unterschiedliche Steigraten.
- Thermikzentrum.
- Wolken.
- Wind.
- Variometer.
- Akustische Steig- und Sinkanzeige.

Ergebnis: Der Spieler kann Thermik suchen und auskurbeln.

### Phase 5: Streckenflug
- Große Spielwelt.
- Navigationskarte.
- Wendepunkte.
- Freier Streckenflug.
- Flugaufzeichnung.

Ergebnis: Ein vollständiger Streckenflug ist möglich.

### Phase 6: NPC-KI
- NPC-Flugzeuge.
- Eigenständige Thermiksuche.
- Kreisflug.
- Reisegeschwindigkeit.
- Unterschiedliche Flugstile.

Ergebnis: Die Welt ist mit eigenständig fliegenden Segelflugzeugen bevölkert.

### Phase 7: Wettbewerb
- Rennmodus.
- Start- und Ziellinie.
- Wendepunkte.
- Zeitmessung.
- Rangliste.
- Vergleich mit NPCs.

Ergebnis: Vollständige Streckenflugrennen sind möglich.

### Phase 8: Feinschliff
- Performanceoptimierung.
- Sounddesign.
- Verbesserte Grafik.
- Zusätzliche Wettereffekte.
- Benutzeroberfläche.
- Einstellungsmenü.
- macOS-Build.

Ergebnis: Eine eigenständig lauffähige Mac-Anwendung.

## 19. Qualitätsanforderungen

Prioritäten in dieser Reihenfolge:

1. Gutes und nachvollziehbares Fluggefühl.
2. Funktionierende Flugphysik.
3. Spaß beim Finden und Auskurbeln von Thermik.
4. Funktionierende Wölbklappen und Bremsklappen.
5. Interessantes Streckenflug-Erlebnis.
6. Glaubwürdige NPC-Flugzeuge.
7. Minimalistische, atmosphärische 3D-Grafik.

Vermeide es, zu früh zu viel Zeit in Grafik und Details zu investieren.

Die Flugphysik soll unabhängig von der Bildrate mit einer geeigneten festen Physik-Zeitschrittberechnung laufen.

Achte besonders auf numerische Stabilität und darauf, dass das Flugzeug nicht unkontrolliert beschleunigt oder sich unrealistisch verhält.

Erstelle automatisierte Tests für wichtige Berechnungen der Flugphysik, soweit sinnvoll.

## 20. Zusammenarbeit mit dem Coding Agenten

Arbeite selbstständig und triff sinnvolle technische Entscheidungen.

Stelle nur Rückfragen, wenn sie für grundlegende Architekturentscheidungen unbedingt notwendig sind.

Wichtig:
- Erstelle zunächst einen konkreten technischen Umsetzungsplan.
- Lege die Projektstruktur fest.
- Dokumentiere die Flugphysik und die verwendeten Annahmen.
- Entwickle in kleinen, überprüfbaren Schritten.
- Starte das Projekt nach jeder wesentlichen Entwicklungsphase.
- Behebe Fehler, bevor du mit der nächsten Phase weitermachst.
- Hinterlasse keine wichtigen Funktionen als bloße Platzhalter.
- Erstelle eine README mit Installations- und Startanleitung für macOS.
- Sorge dafür, dass das Projekt jederzeit lokal ausführbar bleibt.

Beginne mit einem funktionierenden 3D-Prototyp und erweitere diesen schrittweise zu einem vollständigen minimalistischen Segelflug-Streckensimulator.

Das wichtigste Ziel ist ein überzeugendes Fluggefühl: Der Spieler soll die Freude erleben, mit einem Segelflugzeug eine Thermik zu finden, sie sauber auszukurbeln, Höhe aufzubauen und anschließend möglichst effizient zur nächsten Wolke zu gleiten.