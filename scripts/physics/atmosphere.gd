class_name Atmosphere
extends RefCounted
## Vereinfachte Standardatmosphäre (ISA, Troposphäre).
## Liefert die Luftdichte in Abhängigkeit der Höhe über Meer.

const RHO0 := 1.225        # kg/m³ auf Meereshöhe
const G := 9.80665         # m/s²


static func density(altitude: float) -> float:
	var h := clampf(altitude, -500.0, 11000.0)
	return RHO0 * pow(1.0 - 2.25577e-5 * h, 4.25588)


## Umrechnung wahre Fluggeschwindigkeit -> angezeigte (IAS).
static func tas_to_ias(tas: float, altitude: float) -> float:
	return tas * sqrt(density(altitude) / RHO0)


static func ias_to_tas(ias: float, altitude: float) -> float:
	return ias * sqrt(RHO0 / density(altitude))
