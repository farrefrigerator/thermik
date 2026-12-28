class_name GliderParams
extends Resource
## Massen-, Geometrie- und Aerodynamikdaten eines Segelflugzeugtyps (SI-Einheiten).
## Die Werte sind plausibel gewählt, nicht die eines realen Musters.
## Herleitung und Annahmen: docs/FLUGPHYSIK.md

const G := 9.80665

@export var id := "racer15"
@export var type_name := "Rennklasse 15 m (Wölbklappen)"
@export var description := ""

# --- Masse und Geometrie ---
@export var mass := 400.0                 # kg, Abfluggewicht (ohne Wasser)
@export var ballast_max := 150.0          # kg Wasserballast (0 = keine Tanks)
var empty_mass := 400.0                   # Masse ohne Wasser
@export var wing_area := 10.5             # m²
@export var span := 15.0                  # m
@export var mean_chord := 0.72            # m
@export var oswald := 0.92                # Oswald-Faktor (induzierter Widerstand)
@export var inertia := Vector3(1700.0, 900.0, 2500.0)  # Ix (Rollen), Iy (Nicken), Iz (Gieren) in kg·m²

# --- Auftrieb ---
@export var cl_alpha := 5.6               # Auftriebsanstieg 1/rad (endliche Streckung)
@export var alpha0 := -0.075              # Nullauftriebswinkel bezogen auf die Rumpfachse (rad)
@export var cl_min := -0.85               # negativer Maximalauftrieb

# --- Profilwiderstand: cd0 + profile_k * (CL - CL_opt)^2 ---
@export var profile_k := 0.010

# --- Wölbklappenstufen (Index 0 = am negativsten) ---
@export var flap_names := PackedStringArray(["-2", "-1", "0", "+1", "+2", "L"])
@export var flap_dcl := PackedFloat32Array([-0.20, -0.10, 0.0, 0.12, 0.24, 0.45])
@export var flap_cl_opt := PackedFloat32Array([0.22, 0.40, 0.60, 0.85, 1.05, 1.30])
@export var flap_cd0 := PackedFloat32Array([0.0079, 0.0080, 0.0082, 0.0086, 0.0092, 0.0175])
@export var flap_clmax := PackedFloat32Array([1.30, 1.42, 1.52, 1.62, 1.72, 1.95])
@export var flap_deflection_deg := PackedFloat32Array([-6.0, -3.0, 0.0, 5.0, 10.0, 32.0])
@export var neutral_flap := 2

# --- Trudeln (Autorotation im überzogenen Zustand) ---
@export var spin_entry := 1.0             # s voll gezogen mit vollem Seitenruder im Abriss bis zum Trudeln
@export var spin_rate := 1.7              # rad/s Gierdrehung im ausgebildeten Trudeln
@export var spin_alpha := 0.66            # rad Anstellwinkel im Trudeln (38 Grad)
@export var spin_self_recover := false    # Ruder loslassen beendet das Trudeln (gutmütige Schulflugzeuge)

# --- Fahrwerk ---
@export var gear_retractable := true      # Einziehfahrwerk (sonst fest ausgefahren)
@export var gear_cd := 0.0011             # Zusatzwiderstand des ausgefahrenen Rads (bezogen auf die Flügelfläche)

# --- Bremsklappen (Schempp-Hirth, Oberseite) ---
@export var airbrake_cd := 0.065          # Zusatzwiderstand bei voll ausgefahren
@export var airbrake_cl_loss := 0.10      # Auftriebsverlust
@export var airbrake_clmax_loss := 0.15

# --- Nickmoment ---
@export var trim_cl := 0.55               # bei Höhenruder 0 und Neutralklappe getrimmter Auftriebsbeiwert
@export var cm_alpha := -0.8              # statische Längsstabilität
@export var cm_de := 0.35                 # Höhenruderwirksamkeit (Ausschlag normiert -1..1); real etwa 1/rad bei ±20°
@export var cm_q := -20.0                 # Nickdämpfung
@export var cm_flap_per_dcl := -0.05      # kopflastiges Moment positiver Klappen
@export var cm_accel := 0.09              # Phygoide-Dämpfung: Nickmoment aus Bahnbeschleunigung (dV/dt / g)

# --- Rollmoment ---
@export var roll_beta := -0.14            # V-Form-Effekt
@export var roll_p := -0.55               # Rolldämpfung
@export var roll_r_per_cl := 0.08         # Rollmoment aus Gierrate (Außenflügel schneller)
@export var roll_da := 0.077              # Querruderwirksamkeit (45 zu 45 Grad in etwa 4,5 s bei 90 km/h)

# --- Giermoment ---
@export var yaw_beta := 0.06              # Richtungsstabilität (Windfahne)
@export var yaw_r := -0.08                # Gierdämpfung
@export var yaw_p_per_cl := -0.08         # negatives Wendemoment aus Rollrate
@export var yaw_dr := 0.02                # Seitenruderwirksamkeit
@export var yaw_da_per_cl := -0.008       # negatives Wendemoment der Querruder

# --- Seitenkraft ---
@export var side_beta := -0.6

# --- Grenzen ---
@export var vne := 75.0                   # m/s IAS (270 km/h)
@export var max_load := 7.5

# --- Motor (Eigenstarter): Propeller auf ausfahrbarem Mast hinter dem Cockpit ---
@export var motor := false
@export var motor_static := 1500.0        # N Standschub in Meereshöhe
@export var motor_slope := 18.0           # N weniger Schub je m/s Fahrt
@export var motor_cd := 0.028             # Zusatzwiderstand bei ausgefahrenem, stehendem Propeller
@export var fuel_max := 8.0               # l
@export var fuel_flow := 22.0             # l/h bei Vollgas

# --- Darstellung ---
@export var flex := 0.045                 # Durchbiegung der Flügelspitze bei 1 g, Anteil der Halbspannweite
@export var visual_span := 15.0
@export var has_flaps := true
@export var seats := 1                    # 2 = Doppelsitzer (im Mehrspieler mit zweitem Piloten)
@export var look := "gfk"                 # Bauform für das 3D-Modell: "gfk", "ka8", "ask13"
@export var root_chord := 0.95            # m Flügeltiefe an der Wurzel und am Randbogen (Darstellung)
@export var tip_chord := 0.42
@export var dihedral := 2.5               # Grad V-Form (Darstellung)
@export var sweep := 0.0                  # Grad Pfeilung, + = nach vorn (Darstellung)

# --- Verschmutzung ---
@export var laminar := 1.0                # wie empfindlich das Profil auf Mücken und Nässe reagiert (0..1)
@export var wipers := false               # Mückenputzer an den Flügeln

var _cm0 := 0.0


func setup() -> GliderParams:
	_cm0 = -cm_alpha * alpha_for_cl(trim_cl, float(neutral_flap), 0.0)
	empty_mass = mass
	return self


## Wasserballast (kg) setzen: ändert die Masse und damit die Flächenbelastung
func set_ballast(kg: float) -> void:
	mass = empty_mass + clampf(kg, 0.0, ballast_max)


func ballast() -> float:
	return mass - empty_mass


func flap_count() -> int:
	return flap_names.size()


func flap_at(arr: PackedFloat32Array, pos: float) -> float:
	var n := arr.size()
	if n == 0:
		return 0.0
	var p := clampf(pos, 0.0, float(n - 1))
	var i := int(floor(p))
	if i >= n - 1:
		return arr[n - 1]
	var f := p - float(i)
	return lerpf(arr[i], arr[i + 1], f)


func weight() -> float:
	return mass * G


func aspect_ratio() -> float:
	return span * span / wing_area


func induced_k() -> float:
	return 1.0 / (PI * oswald * aspect_ratio())


func cm0() -> float:
	return _cm0


func alpha_for_cl(cl: float, flap_pos: float, brake: float) -> float:
	return (cl - flap_at(flap_dcl, flap_pos) + brake * airbrake_cl_loss) / cl_alpha + alpha0


func clmax_at(flap_pos: float, brake: float) -> float:
	return flap_at(flap_clmax, flap_pos) - brake * airbrake_clmax_loss


## Widerstandsbeiwert bei anliegender Strömung. Wird von Flugmodell UND Polare benutzt,
## damit beide garantiert dieselbe Leistung beschreiben.
func drag_for_cl(cl: float, flap_pos: float, brake: float) -> float:
	var d := cl - flap_at(flap_cl_opt, flap_pos)
	return flap_at(flap_cd0, flap_pos) + profile_k * d * d + induced_k() * cl * cl + brake * airbrake_cd


## Höhenruderstellung (inkl. Trimmung), bei der das Nickmoment für den
## gegebenen Anstellwinkel verschwindet.
func elevator_for_alpha(alpha: float, flap_pos: float, q_hat: float = 0.0) -> float:
	var dcm := cm_flap_per_dcl * flap_at(flap_dcl, flap_pos)
	return -(_cm0 + cm_alpha * alpha + dcm + cm_q * q_hat) / cm_de


# ------------------------------------------------------------------
# Mustertypen
# ------------------------------------------------------------------

static func racer_15m() -> GliderParams:
	var p := GliderParams.new()
	p.description = "Leistungsflugzeug mit Wölbklappen. Beste Gleitzahl etwa 43, geringstes Sinken etwa 0,6 m/s."
	p.wipers = true
	return p.setup()


static func club_class() -> GliderParams:
	var p := GliderParams.new()
	p.id = "club"
	p.type_name = "Clubklasse (ohne Wölbklappen)"
	p.description = "Gutmütiges Vereinsflugzeug. Beste Gleitzahl etwa 34, langsamer, wendiger, ohne Wölbklappen."
	p.mass = 360.0
	p.ballast_max = 0.0
	p.wing_area = 12.4
	p.span = 15.0
	p.mean_chord = 0.85
	p.oswald = 0.88
	p.inertia = Vector3(1450.0, 850.0, 2150.0)
	p.cl_alpha = 5.3
	p.alpha0 = -0.08
	p.profile_k = 0.012
	p.flap_names = PackedStringArray(["0"])
	p.flap_dcl = PackedFloat32Array([0.0])
	p.flap_cl_opt = PackedFloat32Array([0.60])
	p.flap_cd0 = PackedFloat32Array([0.0105])
	p.flap_clmax = PackedFloat32Array([1.50])
	p.flap_deflection_deg = PackedFloat32Array([0.0])
	p.neutral_flap = 0
	p.airbrake_cd = 0.075
	p.trim_cl = 0.6
	p.roll_da = 0.065
	p.yaw_dr = 0.02
	p.vne = 69.0
	p.has_flaps = false
	p.laminar = 0.85
	p.spin_entry = 2.0             # gutmütiger: trudelt nur mit Nachdruck
	p.spin_rate = 1.4
	p.spin_self_recover = true
	return p.setup()


## Doppelsitziges Schulflugzeug: zwei Personen an Bord, festes Rad, sehr gutmütig
static func two_seater() -> GliderParams:
	var p := GliderParams.new()
	p.id = "trainer2"
	p.type_name = "Doppelsitzer (Schulflugzeug)"
	p.description = "Zweisitziges Schulflugzeug mit festem Rad. Beste Gleitzahl etwa 33, gutmütig, im Mehrspieler mit Fluglehrer oder Freund hinten."
	p.mass = 540.0
	p.ballast_max = 0.0
	p.wing_area = 17.9
	p.span = 17.0
	p.mean_chord = 1.08
	p.oswald = 0.86
	p.inertia = Vector3(2600.0, 1500.0, 3800.0)
	p.cl_alpha = 5.4
	p.alpha0 = -0.08
	p.profile_k = 0.012
	p.flap_names = PackedStringArray(["0"])
	p.flap_dcl = PackedFloat32Array([0.0])
	p.flap_cl_opt = PackedFloat32Array([0.62])
	p.flap_cd0 = PackedFloat32Array([0.0108])
	p.flap_clmax = PackedFloat32Array([1.48])
	p.flap_deflection_deg = PackedFloat32Array([0.0])
	p.neutral_flap = 0
	p.airbrake_cd = 0.085
	p.trim_cl = 0.6
	p.roll_da = 0.078
	p.yaw_dr = 0.02
	p.vne = 77.0
	p.has_flaps = false
	p.seats = 2
	p.laminar = 0.75
	p.gear_retractable = false
	p.spin_entry = 2.5
	p.spin_rate = 1.3
	p.spin_self_recover = true
	return p.setup()


## Eigenstarter der 18-m-Klasse (Vorbild DG-808C: 18 m, 11,8 m², 53 PS, Gleitzahl um 50)
static func self_launcher() -> GliderParams:
	var p := GliderParams.new()
	p.id = "motor18"
	p.type_name = "Eigenstarter 18 m (Wölbklappen, Motor)"
	p.description = "18-m-Leistungsflugzeug mit ausklappbarem Motor. Beste Gleitzahl etwa 49. Startet aus eigener Kraft und kommt mit Motor heim. Ausgeklappt und ohne Schub gleitet es nur noch wie ein alter Schulgleiter, und er springt nicht immer sofort an: früh genug entscheiden, über einem landbaren Feld. Motorlauf beendet die Wertung."
	p.mass = 450.0
	p.ballast_max = 150.0
	p.wing_area = 11.8
	p.span = 18.0
	p.mean_chord = 0.68
	p.oswald = 0.93
	p.inertia = Vector3(2600.0, 1000.0, 3400.0)
	p.cl_alpha = 5.8
	p.roll_da = 0.080
	p.yaw_dr = 0.021
	p.flex = 0.075
	p.visual_span = 18.0
	p.wipers = true
	p.motor = true
	return p.setup()


## Gemeinsames der Holz-und-Stoff-Flugzeuge: ein Profil, festes Rad mit Kufe, gutmütig
static func _oldtimer() -> GliderParams:
	var p := GliderParams.new()
	p.ballast_max = 0.0
	p.flap_names = PackedStringArray(["0"])
	p.flap_dcl = PackedFloat32Array([0.0])
	p.flap_deflection_deg = PackedFloat32Array([0.0])
	p.neutral_flap = 0
	p.has_flaps = false
	p.gear_retractable = false
	p.spin_self_recover = true
	p.vne = 200.0 / 3.6
	p.max_load = 6.0
	return p


## Ka 8 B (Vorbild: 15 m, 14,15 m², 191 kg leer, Gleitzahl 27 bei 73 km/h, Sinken 0,67 bei 60)
static func ka8() -> GliderParams:
	var p := _oldtimer()
	p.id = "ka8"
	p.type_name = "Ka 8 B (Holz und Stoff, Einsitzer)"
	p.description = "Der Klassiker nach dem ersten Alleinflug. Gleitzahl 27, aber sie kreist mit 65 km/h eng im schwächsten Bart und landet fast im Schritttempo. Gegen den Wind geht wenig: höchstens 200 km/h."
	p.mass = 285.0
	p.wing_area = 14.15
	p.span = 15.0
	p.mean_chord = 0.95
	p.oswald = 0.86
	p.inertia = Vector3(1050.0, 620.0, 1600.0)
	p.cl_alpha = 5.3
	p.alpha0 = -0.09
	p.profile_k = 0.013
	p.flap_cl_opt = PackedFloat32Array([0.72])
	p.flap_cd0 = PackedFloat32Array([0.0144])
	p.flap_clmax = PackedFloat32Array([1.52])
	p.airbrake_cd = 0.080
	p.trim_cl = 0.75
	p.roll_da = 0.058
	p.yaw_da_per_cl = -0.011       # kräftiges negatives Wendemoment
	p.gear_cd = 0.0
	p.spin_entry = 2.0
	p.spin_rate = 1.5
	p.flex = 0.03
	p.laminar = 0.4
	p.look = "ka8"
	p.root_chord = 1.30
	p.tip_chord = 0.55
	p.dihedral = 3.0
	p.sweep = 1.3
	return p.setup()


## ASK 13 (Vorbild: 16 m, 17,5 m², 295 kg leer, 480 kg, Gleitzahl 27 bei 85 km/h, Sinken 0,8 bei 68)
static func ask13() -> GliderParams:
	var p := _oldtimer()
	p.id = "ask13"
	p.type_name = "ASK 13 (Holz und Stoff, Doppelsitzer)"
	p.description = "Generationen haben auf ihr das Fliegen gelernt, viele davon in Oerlinghausen gebaut. Gleitzahl 27, gutmütig, mit nach vorn gepfeiltem Flügel und Kufe. Im Mehrspieler mit zweitem Piloten hinten."
	p.mass = 460.0
	p.wing_area = 17.5
	p.span = 16.0
	p.mean_chord = 1.12
	p.oswald = 0.84
	p.inertia = Vector3(1900.0, 1250.0, 2900.0)
	p.cl_alpha = 5.2
	p.alpha0 = -0.09
	p.profile_k = 0.013
	p.flap_cl_opt = PackedFloat32Array([0.70])
	p.flap_cd0 = PackedFloat32Array([0.0128])
	p.flap_clmax = PackedFloat32Array([1.62])
	p.airbrake_cd = 0.085
	p.trim_cl = 0.72
	p.roll_da = 0.066
	p.yaw_da_per_cl = -0.011
	p.gear_cd = 0.0
	p.spin_entry = 2.2
	p.spin_rate = 1.5
	p.flex = 0.03
	p.seats = 2
	p.laminar = 0.35
	p.look = "ask13"
	p.root_chord = 1.45
	p.tip_chord = 0.60
	p.dihedral = 5.0
	p.sweep = 6.0
	return p.setup()


## Offene Klasse (Vorbild ASW 22 BL: um 26 m, 16,7 m², Gleitzahl 60, Sinken 0,41 bei 67 km/h)
static func open_class() -> GliderParams:
	var p := GliderParams.new()
	p.id = "open25"
	p.type_name = "Offene Klasse 25 m (Wölbklappen)"
	p.description = "Die Königsklasse: 25 m Spannweite, Gleitzahl um 60. Aus 1000 m Höhe kommt man rund 60 km weit. Dafür rollt sie träge, will früh und mit viel Seitenruder in die Kurve gelegt werden und braucht beim Landen Platz für die Flügel."
	p.mass = 560.0
	p.ballast_max = 190.0
	p.wing_area = 16.3
	p.span = 25.0
	p.mean_chord = 0.68
	p.oswald = 0.95
	p.inertia = Vector3(7200.0, 1300.0, 8200.0)
	p.cl_alpha = 6.0
	p.profile_k = 0.009
	p.flap_cd0 = PackedFloat32Array([0.0072, 0.0072, 0.0074, 0.0078, 0.0084, 0.0170])
	p.airbrake_cd = 0.050
	p.roll_da = 0.088
	p.yaw_dr = 0.019
	p.yaw_da_per_cl = -0.010
	p.vne = 280.0 / 3.6
	p.max_load = 6.0
	p.flex = 0.095
	p.visual_span = 25.0
	p.wipers = true
	p.root_chord = 0.92
	p.tip_chord = 0.34
	p.spin_entry = 1.2
	p.spin_rate = 1.2
	return p.setup()


static func all_types() -> Array[GliderParams]:
	return [racer_15m(), self_launcher(), open_class(), club_class(), ka8(), two_seater(), ask13()]


static func by_id(type_id: String) -> GliderParams:
	for p in all_types():
		if p.id == type_id:
			return p
	return racer_15m()
