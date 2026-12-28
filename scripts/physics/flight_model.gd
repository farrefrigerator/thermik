class_name FlightModel
extends RefCounted
## Vereinfachtes 6-DOF-Flugmodell eines Segelflugzeugs.
##
## Völlig unabhängig von Szenenbaum und Grafik: Zustand, Kräfte, Momente und
## Integration. Wind/Thermik und Geländehöhe kommen über Callables herein.
## Physik und Annahmen: docs/FLUGPHYSIK.md
##
## Achsen (Godot): Körper -Z = vorn, +Y = oben, +X = rechts. Welt: -Z = Norden, +X = Osten.
## Drehraten werden in der Luftfahrtkonvention gespeichert: p (Rollen rechts),
## q (Nicken hoch), r (Gieren rechts).

signal touched_down(vertical_speed: float)
signal crashed_signal(reason: String)

const G := 9.80665
const MAX_SUBSTEP := 1.0 / 120.0
const GEAR_HEIGHT := 0.65
const BELLY_HEIGHT := 0.42             # Schwerpunkt über Grund, wenn der Rumpf aufliegt
const GEAR_TIME := 3.0                 # s zum Ein- oder Ausfahren
const MAX_SPEED := 150.0

var params: GliderParams
var air_sampler: Callable      ## func(pos: Vector3) -> Vector3  (Luftbewegung in Weltkoordinaten)
var ground_sampler: Callable   ## func(x: float, z: float) -> float  (Geländehöhe)

# ---------------- Zustand ----------------
var position := Vector3.ZERO
var velocity := Vector3.ZERO           # Bahngeschwindigkeit über Grund, Welt
var basis := Basis.IDENTITY            # Körper -> Welt
var omega := Vector3.ZERO              # (p, q, r) in rad/s

# ---------------- Kommandos (vom Piloten / der KI) ----------------
var cmd_elevator := 0.0                # -1..1, +1 = Knüppel voll gezogen
var cmd_aileron := 0.0                 # -1..1, +1 = rechts rollen
var cmd_rudder := 0.0                  # -1..1, +1 = rechts gieren
var cmd_airbrake := 0.0                # 0..1
var cmd_flap := 0                      # Stufenindex
var gear_down := true                  # Fahrwerkshebel: ausgefahren
var wheel_brake := 0.0                 # Radbremse 0..1 (eigene Taste; volle Bremsklappen bremsen auch)
var crash_details := ""                # Fahrt, Sinken, Querlage beim Bruch (zur Erklärung)
var buffet := 0.0                      # Schütteln vor und im Abriss 0..1
static var NO_TIP := OS.get_environment("THERMIK_NO_TIP") != ""   ## nur für Vergleichstests
var ground_effect := 1.0               # Faktor für den induzierten Widerstand (Bodennähe < 1)
var _buf_n1 := 0.0
var _buf_n2 := 0.0
var tip_interval := 1.0 / 30.0         # s zwischen zwei Abtastungen der Luft an den Flügelspitzen
var tip_gust := 0.0                    # Steigen rechts minus links (m/s), für Moment und Anzeige
var _tip_t := 0.0
var ext_force := Vector3.ZERO          # Seilkraft beim Start (Winde, Schlepp), Welt, N
var ext_force_fn: Callable             # wenn gesetzt: Seilkraft in jedem Teilschritt neu (func(h) -> Vector3)
var elevator_trim := 0.0               # wird zum Höhenruder addiert

# ---------------- tatsächliche Ruderstellungen ----------------
var elevator := 0.0
var aileron := 0.0
var rudder := 0.0
var airbrake := 0.0
var flap_pos := 0.0                    # kontinuierlicher Stufenindex (fährt sichtbar)
var gear_pos := 1.0                    # 0 = eingefahren, 1 = ausgefahren
var belly := false                     # auf dem Rumpf gelandet (Fahrwerk war eingefahren)
var rollout := false                   # rollt nach einer Landung aus (kein Startlauf)

# ---------------- Motor (nur Eigenstarter) ----------------
const MOTOR_TIME := 11.0               # s zum Aus- oder Einfahren des Masts
const MOTOR_CRANK := 3.0               # s Anlassen je Versuch
const MOTOR_STOP := 6.0                # s bis der Propeller steht und senkrecht ausgerichtet ist
const MOTOR_VMAX := 44.0               # m/s (160 km/h): schneller lässt sich der Mast nicht ausfahren
var motor_on := false                  # Hauptschalter: an = ausfahren, anlassen, laufen
var motor_pos := 0.0                   # Mast 0 = eingefahren, 1 = ausgefahren
var motor_rpm := 0.0                   # 0..1
var motor_fuel := 0.0                  # l
var motor_time := 0.0                  # s Laufzeit in diesem Flug
var motor_dead := false                # springt nicht an (erst einfahren, dann neuer Versuch)
var motor_faults := true               # Startverweigerung möglich (Einstellung)
var motor_note := ""                   # Meldung für die Anzeige, wird dort geleert
var _motor_t := 0.0

# ---------------- Verschmutzung (siehe scripts/aircraft/wing_soil.gd) ----------------
var bugs := 0.0                        # Mücken auf der Flügelnase 0 = sauber, 1 = dicht
var wet := 0.0                         # Wassertropfen auf dem Flügel 0..1
var wiping := 0.0                      # s, die der Mückenputzer noch läuft

# ---------------- abgeleitete Größen ----------------
var air_velocity := Vector3.ZERO       # Wind + Vertikalbewegung am Flugzeug
var tas := 0.0
var ias := 0.0
var alpha := 0.0
var beta := 0.0
var cl := 0.0
var cd := 0.0
var stall := 0.0                       # 0 = anliegend, 1 = voll abgerissen
var load_factor := 1.0
var density := Atmosphere.RHO0
var agl := 1000.0
var on_ground := false
var flutter := 0.0                     # Flattern über der Höchstfahrt 0..1
var stopped := false
var crashed := false
var crash_reason := ""
var te_vario := 0.0                    # Total-Energie-Variometer (geglättet, m/s)
var time := 0.0

var _pos_rest := Vector3.ZERO          # Rundungsrest der Position (siehe _integrate)
var _stall_bias := 1.0
var _was_stalled := false
var _prev_energy := NAN
var _prev_tas := NAN
var _accel := 0.0                      # geglättete Bahnbeschleunigung (m/s²)
var _rng := RandomNumberGenerator.new()


func _init(p: GliderParams = null) -> void:
	params = p if p != null else GliderParams.racer_15m()
	cmd_flap = params.neutral_flap
	flap_pos = float(params.neutral_flap)
	_rng.randomize()


# ------------------------------------------------------------------
# Lage
# ------------------------------------------------------------------

func forward() -> Vector3:
	return -basis.z


## Kurs in Grad (0 = Nord, 90 = Ost)
func heading_deg() -> float:
	var f := forward()
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)


func track_deg() -> float:
	var v := Vector2(velocity.x, velocity.z)
	if v.length() < 0.5:
		return heading_deg()
	return fposmod(rad_to_deg(atan2(v.x, -v.y)), 360.0)


func bank() -> float:
	return atan2(-basis.x.y, basis.y.y)


func pitch() -> float:
	return asin(clampf(forward().y, -1.0, 1.0))


func ground_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Energiehöhe (Höhe + kinetische Energie bezogen auf die Luft)
func energy_height() -> float:
	return position.y + tas * tas / (2.0 * G)


func reset(pos: Vector3, heading_rad: float, ias_ms: float) -> void:
	position = pos
	_pos_rest = Vector3.ZERO
	basis = Basis(Vector3.UP, -heading_rad)
	density = Atmosphere.density(pos.y)
	var t := Atmosphere.ias_to_tas(ias_ms, pos.y)
	velocity = forward() * t
	omega = Vector3.ZERO
	on_ground = false
	stopped = false
	crashed = false
	crash_reason = ""
	cmd_airbrake = 0.0
	airbrake = 0.0
	cmd_flap = params.neutral_flap
	flap_pos = float(cmd_flap)
	cmd_aileron = 0.0
	cmd_rudder = 0.0
	cmd_elevator = 0.0
	elevator = 0.0
	aileron = 0.0
	rudder = 0.0
	elevator_trim = trim_for_ias(ias_ms, flap_pos)
	_prev_energy = NAN
	_prev_tas = NAN
	_accel = 0.0
	te_vario = 0.0
	# Anstellwinkel für den Geradeausflug gleich einstellen, damit der Start ruhig ist
	var q := 0.5 * Atmosphere.RHO0 * ias_ms * ias_ms
	var a := params.alpha_for_cl(params.weight() / (q * params.wing_area), flap_pos, 0.0)
	basis = basis * Basis(Vector3.RIGHT, a)
	tas = t
	ias = ias_ms
	# In der Luft (Start nach dem Ausklinken) ist das Fahrwerk schon eingefahren
	var gh0: float = ground_sampler.call(pos.x, pos.z) if ground_sampler.is_valid() else -INF
	gear_down = pos.y - gh0 < 50.0 or not params.gear_retractable
	gear_pos = 1.0 if gear_down else 0.0
	belly = false
	rollout = false
	ext_force = Vector3.ZERO
	motor_on = false
	motor_pos = 0.0
	motor_rpm = 0.0
	motor_fuel = params.fuel_max if params.motor else 0.0
	motor_time = 0.0
	motor_dead = false
	motor_note = ""
	_motor_t = 0.0
	flutter = 0.0
	bugs = 0.0
	wet = 0.0
	wiping = 0.0


## Darstellung einer Aufzeichnung: Teile, die sich erst bewegen müssen (Zustand wie Glider.net_flags)
func step_visuals(flags: int, dt: float) -> void:
	motor_pos = move_toward(motor_pos, 1.0 if (flags & 64) != 0 else 0.0, dt / MOTOR_TIME)
	motor_rpm = move_toward(motor_rpm, 1.0 if (flags & 128) != 0 else 0.0, dt * 0.5)


## Am Boden abstellen (Startaufstellung): steht, Rad ausgefahren, Nase leicht hoch
func place_on_ground(pos: Vector3, heading_rad: float) -> void:
	reset(pos, heading_rad, 25.0)
	var gh: float = ground_sampler.call(pos.x, pos.z) if ground_sampler.is_valid() else pos.y
	position = Vector3(pos.x, gh + GEAR_HEIGHT, pos.z)
	basis = Basis(Vector3.UP, -heading_rad) * Basis(Vector3.RIGHT, deg_to_rad(2.0))
	velocity = Vector3.ZERO
	omega = Vector3.ZERO
	tas = 0.0
	ias = 0.0
	agl = GEAR_HEIGHT
	on_ground = true
	stopped = true
	gear_down = true
	gear_pos = 1.0
	belly = false
	elevator_trim = trim_for_ias(100.0 / 3.6, flap_pos)
	_prev_energy = NAN
	_prev_tas = NAN


## Höhenrudertrimmung für Geradeausflug bei gegebener IAS.
func trim_for_ias(ias_ms: float, fpos: float) -> float:
	var q := 0.5 * Atmosphere.RHO0 * maxf(ias_ms, 10.0) * maxf(ias_ms, 10.0)
	var c := params.weight() / (q * params.wing_area)
	return params.elevator_for_alpha(params.alpha_for_cl(c, fpos, 0.0), fpos)


# ------------------------------------------------------------------
# Aerodynamik (statisch, damit Tests und Polare dieselben Formeln nutzen)
# ------------------------------------------------------------------

## Liefert (CL, CL_anliegend, Abrissgrad 0..1, CD)
## ge: Bodeneffekt-Faktor für den induzierten Widerstand (1 = frei, kleiner in Bodennähe)
## soil: verschmutzter Flügel (x = mehr Profilwiderstand als Anteil, y = weniger Höchstauftrieb)
static func aero_coefficients(p: GliderParams, a: float, fpos: float, brake: float, ge: float = 1.0, soil := Vector2.ZERO) -> Vector4:
	var dcl := p.flap_at(p.flap_dcl, fpos)
	var clmax := p.clmax_at(fpos, brake) - soil.y
	var loss := brake * p.airbrake_cl_loss
	var cl_lin := p.cl_alpha * (a - p.alpha0) + dcl - loss
	var a_pos := (clmax - dcl + loss) / p.cl_alpha + p.alpha0
	var a_neg := (p.cl_min - dcl + loss) / p.cl_alpha + p.alpha0
	var cl_att := clampf(cl_lin, p.cl_min, clmax)
	# weicher Übergang in die abgelöste Strömung (Breite etwa 1 Grad)
	var s_pos := 1.0 / (1.0 + exp(-(a - a_pos - 0.012) / 0.018))
	var s_neg := 1.0 / (1.0 + exp((a - a_neg + 0.012) / 0.018))
	var sigma := clampf(s_pos + s_neg, 0.0, 1.0)
	var flat := 1.1 * sin(2.0 * a)            # ebene Platte
	var cl_sep: float
	if a >= 0.0:
		cl_sep = lerpf(0.75 * clmax, flat, smoothstep(a_pos, a_pos + 0.35, a))
	else:
		cl_sep = lerpf(0.75 * p.cl_min, flat, smoothstep(-a_neg, -a_neg + 0.35, -a))
	var c_l := (1.0 - sigma) * cl_att + sigma * cl_sep
	var d := cl_att - p.flap_at(p.flap_cl_opt, fpos)
	var c_d := p.flap_at(p.flap_cd0, fpos) * (1.0 + soil.x) + p.profile_k * d * d + p.induced_k() * c_l * c_l * ge \
		+ brake * p.airbrake_cd + sigma * (1.3 * sin(a) * sin(a) + 0.02)
	return Vector4(c_l, cl_att, sigma, c_d)


## Wirkung von Mücken und Wasser: x = Mehrwiderstand (Anteil), y = Verlust an Höchstauftrieb.
## Ein dicht bemückter Laminarflügel verliert rund ein Sechstel der Gleitzahl, ein nasser noch
## etwas mehr und reißt dazu 5 bis 8 km/h früher ab. Alte, dicke Profile stört beides wenig.
func soil() -> Vector2:
	var k := params.laminar
	return Vector2((0.42 * bugs + 0.55 * wet) * k, (0.05 * bugs + 0.20 * wet) * k)


# ------------------------------------------------------------------
# Integration
# ------------------------------------------------------------------

var dumping := false                    # Wasserballast wird abgelassen
const DUMP_RATE := 1.25                  # kg/s (150 kg in zwei Minuten)


func step(dt: float) -> void:
	if dt <= 0.0:
		return
	if dumping:
		var b := params.ballast()
		if b <= 0.0:
			dumping = false
		else:
			params.set_ballast(b - DUMP_RATE * dt)
	var n := int(ceil(dt / MAX_SUBSTEP - 1e-6))
	n = maxi(n, 1)
	var h := dt / float(n)
	for i in n:
		_integrate(h)


## Motorschalter. Liefert die Antwort für die Anzeige.
func toggle_motor() -> String:
	if not params.motor:
		return "Dieses Flugzeug hat keinen Motor"
	if motor_on:
		motor_on = false
		return "Motor aus, Propeller fährt ein"
	if motor_fuel <= 0.0:
		return "Kein Kraftstoff mehr"
	if ias > MOTOR_VMAX and motor_pos < 0.99:
		return "Zu schnell: Motor nur unter %d km/h ausfahren" % roundi(MOTOR_VMAX * 3.6)
	if belly:
		return "Motor geht am Bauch liegend nicht"
	motor_on = true
	return "Motor fährt aus" if motor_pos < 0.99 else "Motor wird angelassen"


func motor_running() -> bool:
	return motor_rpm > 0.5


## Schub bei der jetzigen Fahrt und Dichte (N)
func motor_thrust() -> float:
	return maxf(params.motor_static - params.motor_slope * tas, 0.0) * density / Atmosphere.RHO0 * motor_rpm * motor_rpm


## Ablauf wie beim Vorbild: Mast fährt aus (11 s, währenddessen bremst er schon), der
## Anlasser dreht (3 s), dann läuft der Motor. Abstellen: Propeller auslaufen lassen und
## senkrecht stellen (6 s), einfahren. In der Luft springt er nicht jedes Mal an.
func _step_motor(h: float) -> void:
	if not params.motor:
		return
	if motor_on:
		motor_pos = move_toward(motor_pos, 1.0, h / MOTOR_TIME)
		if motor_pos >= 1.0 and motor_rpm < 0.15 and not motor_dead:
			_motor_t += h
			motor_rpm = minf(_motor_t * 0.05, 0.12)        # Anlasser dreht durch
			if _motor_t >= MOTOR_CRANK:
				_motor_t = 0.0
				var r := _rng.randf()
				if motor_fuel <= 0.0:
					motor_dead = true
					motor_note = "Kein Kraftstoff mehr"
				elif motor_faults and not on_ground and r < 0.04:
					motor_dead = true
					motor_note = "Motor springt nicht an! Landefeld suchen, Propeller einfahren"
				elif motor_faults and not on_ground and r < 0.20:
					motor_note = "Motor zündet nicht, neuer Versuch"
					motor_rpm = 0.0
				else:
					motor_rpm = 0.16
					motor_note = "Motor läuft"
		elif motor_rpm >= 0.15:
			motor_rpm = move_toward(motor_rpm, 1.0, h * 0.5)
			motor_time += h
			motor_fuel = maxf(motor_fuel - params.fuel_flow / 3600.0 * motor_rpm * h, 0.0)
			if motor_fuel <= 0.0:
				motor_on = false
				motor_note = "Kraftstoff leer, Motor steht"
	else:
		_motor_t = 0.0
		motor_rpm = move_toward(motor_rpm, 0.0, h / MOTOR_STOP)
		if motor_rpm <= 0.0 and motor_pos > 0.0:
			motor_pos = move_toward(motor_pos, 0.0, h / MOTOR_TIME)
			if motor_pos <= 0.0:
				motor_dead = false
				motor_note = "Motor eingefahren"


func _update_surfaces(h: float) -> void:
	elevator = move_toward(elevator, clampf(cmd_elevator, -1.0, 1.0), 4.0 * h)
	aileron = move_toward(aileron, clampf(cmd_aileron, -1.0, 1.0), 4.0 * h)
	rudder = move_toward(rudder, clampf(cmd_rudder, -1.0, 1.0), 3.0 * h)
	airbrake = move_toward(airbrake, clampf(cmd_airbrake, 0.0, 1.0), 0.7 * h)
	cmd_flap = clampi(cmd_flap, 0, params.flap_count() - 1)
	flap_pos = move_toward(flap_pos, float(cmd_flap), 1.5 * h)
	if not params.gear_retractable:
		gear_down = true
	elif on_ground:
		gear_down = gear_pos > 0.5     # am Boden lässt sich das Rad nicht bewegen
	gear_pos = move_toward(gear_pos, 1.0 if gear_down else 0.0, h / GEAR_TIME)
	elevator_trim = clampf(elevator_trim, -1.0, 1.0)


func _integrate(h: float) -> void:
	time += h
	_update_surfaces(h)
	if crashed:
		return
	_step_motor(h)
	var p := params
	var saved_pos := position
	var saved_vel := velocity
	var saved_basis := basis

	var wind := Vector3.ZERO
	if air_sampler.is_valid():
		wind = air_sampler.call(position)
		# Luft an beiden Flügeln (bei 70 % der Halbspannweite): steigt sie rechts stärker,
		# hebt sich der rechte Flügel. Das ist der wichtigste Hinweis beim Einkreisen.
		_tip_t -= h
		if _tip_t <= 0.0:
			_tip_t = tip_interval
			var off := basis.x * (p.span * 0.35)
			var wr: Vector3 = air_sampler.call(position + off)
			var wl: Vector3 = air_sampler.call(position - off)
			tip_gust = wr.y - wl.y
	air_velocity = wind
	var va := velocity - wind
	density = Atmosphere.density(position.y)
	var v := va.length()
	tas = v
	ias = v * sqrt(density / Atmosphere.RHO0)

	var vb := basis.transposed() * va
	var u := -vb.z
	var vs := vb.x
	var w := -vb.y
	alpha = atan2(w, u) if v > 0.3 else 0.0
	beta = asin(clampf(vs / maxf(v, 0.3), -1.0, 1.0)) if v > 0.3 else 0.0

	if not is_nan(_prev_tas):
		_accel = lerpf(_accel, clampf((v - _prev_tas) / h, -20.0, 20.0), 1.0 - exp(-h / 0.4))
	_prev_tas = v
	var qbar := 0.5 * density * v * v
	var s := p.wing_area
	var b := p.span
	var c := p.mean_chord
	# Bodeneffekt (McCormick): induzierter Widerstand sinkt, wenn der Flügel weniger als
	# eine Spannweite über dem Boden ist; man schwebt beim Abfangen
	var hw := maxf(agl - 0.2, 0.3)
	var rr := 16.0 * hw / p.span
	ground_effect = (rr * rr) / (1.0 + rr * rr)
	var dirt := soil()
	var co := aero_coefficients(p, alpha, flap_pos, airbrake, ground_effect, dirt)
	cl = co.x
	stall = co.z
	# Vorwarnung: kurz vor dem kritischen Anstellwinkel schüttelt das Flugzeug (Ablösung
	# beginnt an der Flügelwurzel), die Ruder werden weich
	var a_crit := p.alpha_for_cl(p.clmax_at(flap_pos, airbrake) - dirt.y, flap_pos, airbrake)
	buffet = maxf(smoothstep(a_crit - deg_to_rad(2.8), a_crit, alpha), stall) if v > 5.0 else 0.0
	_buf_n1 = lerpf(_buf_n1, _rng.randf_range(-1.0, 1.0), 0.25)
	_buf_n2 = lerpf(_buf_n2, _rng.randf_range(-1.0, 1.0), 0.25)
	cd = co.w + 0.35 * beta * beta + gear_pos * p.gear_cd + motor_pos * p.motor_cd + (0.0012 if wiping > 0.0 else 0.0)
	# Flattern: deutlich über der Höchstfahrt schütteln Flügel und Ruder, kurz bevor es bricht
	flutter = smoothstep(p.vne * 1.08, p.vne * 1.32, ias)
	var cy := p.side_beta * beta

	# ---- Kräfte ----
	var gravity := Vector3(0.0, -p.mass * G, 0.0)
	var aero := Vector3.ZERO
	if v > 0.3:
		var va_hat := va / v
		var lift_dir := basis.x.cross(va_hat)
		var ll := lift_dir.length()
		aero += -va_hat * (qbar * s * cd)
		if ll > 1e-4:
			lift_dir /= ll
			aero += lift_dir * (qbar * s * cl)
			aero += va_hat.cross(lift_dir) * (qbar * s * cy)
	load_factor = aero.dot(basis.y) / (p.mass * G)

	# ---- Momente ----
	var vd := maxf(v, 12.0)  # Dämpfungsterme bei sehr kleiner Fahrt begrenzen
	var ph := omega.x * b / (2.0 * vd)
	var qh := omega.y * c / (2.0 * vd)
	var rh := omega.z * b / (2.0 * vd)
	var eff := 1.0 - 0.5 * stall - 0.15 * buffet
	var cl_ref := clampf(co.y, 0.0, 1.6)

	if stall > 0.3 and not _was_stalled:
		_was_stalled = true
		_stall_bias = 1.0 if _rng.randf() < 0.5 else -1.0
	elif stall < 0.1:
		_was_stalled = false

	# Aufwindunterschied zwischen den Flügeln wirkt wie eine Rollbewegung (gleiche Anstellwinkeländerung)
	# Faktor 1,5: echte Bartränder sind schärfer als das glatte Modellprofil
	var p_gust := 0.0 if NO_TIP else 1.5 * tip_gust / (p.span * 0.7) * b / (2.0 * vd)
	var c_roll := p.roll_beta * beta + p.roll_p * (ph + p_gust) + p.roll_r_per_cl * cl_ref * rh \
		+ p.roll_da * aileron * eff + stall * 0.035 * tanh(40.0 * rh + 0.4 * _stall_bias)
	var a_m := clampf(alpha, -0.8, 0.8)
	var c_pitch := p.cm0() + p.cm_alpha * a_m + p.cm_de * (elevator + elevator_trim) * eff \
		+ p.cm_q * qh + p.cm_flap_per_dcl * p.flap_at(p.flap_dcl, flap_pos) - 0.08 * stall \
		+ p.cm_accel * clampf(_accel / G, -1.0, 1.0)
	var c_yaw := p.yaw_beta * beta + p.yaw_r * rh + p.yaw_p_per_cl * cl_ref * (ph + p_gust) \
		+ p.yaw_dr * rudder + p.yaw_da_per_cl * cl_ref * aileron

	# Trudeln: im überzogenen Zustand mit vollem Seitenruder und gezogenem Knüppel erhält
	# sich die Drehung selbst (Innenflügel stärker abgerissen, Kreiselkopplung hält die Nase
	# oben). Das einfache Profilmodell bildet das nicht von selbst ab, deshalb als eigener
	# Zustand mit Sollwerten. Ausleiten: Seitenruder gegen die Drehung, dann Knüppel nach vorn.
	_spin_logic(h, rh)
	if spinning:
		var r_err := spin_dir * p.spin_rate - omega.z
		c_yaw += 0.09 * r_err
		c_pitch += 1.8 * (p.spin_alpha - alpha) * maxf(elevator, 0.3) - 0.5 * omega.y * c / (2.0 * vd)
		c_roll += 0.012 * spin_dir - 0.02 * (omega.x - spin_dir * p.spin_rate * 0.6)
	# Schütteln: unruhige Ablösung gibt kleine, schnelle Roll- und Nickstöße
	c_roll += (buffet + flutter * 0.5) * 0.006 * _buf_n1
	c_pitch += (buffet + flutter * 0.5) * 0.02 * _buf_n2
	var mom := Vector3(qbar * s * b * c_roll, qbar * s * c * c_pitch, qbar * s * b * c_yaw)
	var ii := p.inertia
	var dp := (mom.x + (ii.y - ii.z) * omega.y * omega.z) / ii.x
	var dq := (mom.y + (ii.z - ii.x) * omega.z * omega.x) / ii.y
	var dr := (mom.z + (ii.x - ii.y) * omega.x * omega.y) / ii.z

	# ---- semi-implizite Euler-Integration ----
	omega += Vector3(dp, dq, dr) * h
	omega /= (1.0 + 0.05 * h)
	omega = omega.limit_length(4.0)
	if ext_force_fn.is_valid():
		ext_force = ext_force_fn.call(h)
	# Der Schub greift am Mast über dem Schwerpunkt an; das Nickmoment gilt als weggetrimmt
	var thrust := forward() * motor_thrust() if motor_rpm > 0.0 else Vector3.ZERO
	velocity += (aero + gravity + ext_force + thrust) / p.mass * h
	if velocity.length() > MAX_SPEED:
		velocity = velocity.normalized() * MAX_SPEED
	# Vector3 hat nur einfache Genauigkeit: 60 km neben der Kartenmitte sind das 4 mm. Der
	# Rundungsrest wird mitgeführt (Kahan), sonst gingen kleine Schritte ganz verloren.
	var move := velocity * h - _pos_rest
	var moved := position + move
	_pos_rest = (moved - position) - move
	position = moved
	var wg := Vector3(omega.y, -omega.z, -omega.x)  # in Godot-Körperachsen
	var ang := wg.length() * h
	if ang > 1e-9:
		basis = (basis * Basis(wg / wg.length(), ang)).orthonormalized()

	_ground_contact(h)

	# ---- Strukturgrenzen ----
	if not on_ground:
		if ias > p.vne * 1.35:
			_crash("Strukturversagen: Höchstgeschwindigkeit weit überschritten")
		elif absf(load_factor) > p.max_load * 1.1:
			_crash("Strukturversagen: Lastvielfaches %.1f g" % load_factor)

	# ---- numerische Absicherung ----
	if not (is_finite(position.x) and is_finite(position.y) and is_finite(position.z)
			and is_finite(velocity.x) and is_finite(velocity.y) and is_finite(velocity.z)
			and is_finite(basis.x.x) and is_finite(omega.x)):
		position = saved_pos
		velocity = saved_vel
		basis = saved_basis
		omega = Vector3.ZERO

	# ---- Total-Energie-Variometer ----
	var e := position.y + tas * tas / (2.0 * G)
	if is_nan(_prev_energy):
		_prev_energy = e
	var raw := (e - _prev_energy) / h
	_prev_energy = e
	te_vario = lerpf(te_vario, clampf(raw, -30.0, 30.0), 1.0 - exp(-h / 0.6))


var spinning := false                  # ausgebildetes Trudeln
var spin_dir := 0.0                    # Drehrichtung (+1 rechts)
var _spin_in_t := 0.0
var _spin_out_t := 0.0


func _spin_logic(h: float, rh: float) -> void:
	if on_ground:
		spinning = false
		return
	if not spinning:
		var pro := stall > 0.5 and elevator > 0.6 and absf(rudder) > 0.7 and (absf(rh) < 0.02 or signf(rudder) == signf(rh))
		_spin_in_t = _spin_in_t + h if pro else maxf(_spin_in_t - 2.0 * h, 0.0)
		if _spin_in_t > params.spin_entry:
			spinning = true
			spin_dir = signf(rudder)
			_spin_out_t = 0.0
		return
	_spin_in_t = 0.0
	# Ausleiten: Gegenseitenruder und Knüppel nicht mehr gezogen
	var anti := rudder * spin_dir < -0.5 and elevator < 0.3
	var neutral := params.spin_self_recover and rudder * spin_dir < 0.3 and elevator < 0.3
	_spin_out_t = _spin_out_t + h if (anti or neutral) else maxf(_spin_out_t - h, 0.0)
	if _spin_out_t > (0.8 if anti else 1.5):
		spinning = false


func _crash(reason: String) -> void:
	if crashed:
		return
	crash_details = "Fahrt %d km/h, Sinken %.1f m/s, Querlage %d°, Lastvielfaches %.1f g" % [roundi(ias * 3.6), maxf(-velocity.y, 0.0), roundi(absf(rad_to_deg(bank()))), load_factor]
	crashed = true
	crash_reason = reason
	velocity = Vector3.ZERO
	omega = Vector3.ZERO
	crashed_signal.emit(reason)


const TAIL_STRIKE := deg_to_rad(8.5)     # größte Längsneigung am Boden (Heck sitzt auf)


func _ground_contact(h: float) -> void:
	if not ground_sampler.is_valid():
		agl = position.y
		return
	var gh: float = ground_sampler.call(position.x, position.z)
	agl = position.y - gh
	var speed := velocity.length()
	var no_wheel := belly or (not on_ground and gear_pos < 0.5)
	var rest_h := BELLY_HEIGHT if no_wheel else GEAR_HEIGHT

	if not on_ground:
		# Flügelspitzen, Nase und Leitwerk gegen das Gelände prüfen
		var half := params.span * 0.5
		var pts := [basis.x * half, -basis.x * half, -basis.z * 2.3, basis.z * 4.3 + basis.y * 1.2]
		for i in pts.size():
			var tp: Vector3 = position + pts[i]
			var th: float = ground_sampler.call(tp.x, tp.z)
			if tp.y < th:
				if i < 2:
					# Randbogen schleift bei Landefahrt: kein Bruch, das Rad setzt gleich auf
					if speed < 30.0 and absf(bank()) < deg_to_rad(25.0) and agl < 2.5:
						continue
					_crash("Flügel hat den Boden berührt")
				elif i == 2:
					_crash("Aufschlag mit der Rumpfnase")
				else:
					_crash("Leitwerk hat den Boden berührt")
				position.y = maxf(position.y, gh + rest_h)
				return
		if agl < rest_h:
			var vz := velocity.y - ground_rate()     # gegen das Gelände, nicht gegen die Waagerechte
			if vz < (-3.0 if no_wheel else -4.0):
				_crash(("Bauchlandung mit hartem Aufsetzen (%.1f m/s Sinken)" if no_wheel else "Harte Landung (%.1f m/s Sinken)") % -vz)
			elif absf(bank()) > deg_to_rad(25.0):
				_crash("Landung mit zu viel Querneigung")
			elif ias > 50.0:
				_crash("Landung mit viel zu hoher Geschwindigkeit")
			else:
				on_ground = true
				belly = no_wheel
				rollout = true
				touched_down.emit(vz)
			position.y = gh + rest_h
			if crashed:
				return

	if on_ground:
		var lift_frac := clampf(load_factor, 0.0, 1.5)
		# abheben, wenn der Auftrieb das Gewicht übersteigt
		var gr_vy := ground_rate()
		if velocity.y > gr_vy + 0.25 and lift_frac > 1.02:
			on_ground = false
			return
		position.y = gh + rest_h
		velocity.y = maxf(velocity.y, gr_vy) if lift_frac > 1.0 else gr_vy
		var hv := Vector3(velocity.x, 0.0, velocity.z)
		var sp := hv.length()
		var fwd := Vector3(forward().x, 0.0, forward().z).normalized()
		if sp > 0.01:
			# Rad: Seitenbewegung wird vom Rad aufgenommen
			var along := hv.dot(fwd)
			hv = hv.lerp(fwd * along, clampf(6.0 * h, 0.0, 1.0))
			sp = hv.length()
			var mu := 0.08 + 0.55 * maxf(airbrake, wheel_brake)  # Radbremse: eigene Taste oder Bremsklappen ganz gezogen
			if belly:
				mu = 0.5 + 0.2 * airbrake       # Rumpf schleift über den Boden
			var decel := mu * G * clampf(1.0 - lift_frac, 0.15, 1.0)
			var ns := maxf(sp - decel * h, 0.0)
			hv = hv * (ns / sp) if sp > 1e-6 else Vector3.ZERO
			velocity.x = hv.x
			velocity.z = hv.z
		# Lage am Boden: Flügel und Rumpf folgen dem Gelände, Rumpf leicht angestellt
		var half := params.span * 0.5
		var rp := position + basis.x * half
		var lp := position - basis.x * half
		var fp := position - basis.z * 2.0
		var bp := position + basis.z * 4.0
		var gr: float = ground_sampler.call(rp.x, rp.z)
		var gl: float = ground_sampler.call(lp.x, lp.z)
		var gf: float = ground_sampler.call(fp.x, fp.z)
		var gb: float = ground_sampler.call(bp.x, bp.z)
		var want_bank := atan2(gl - gr, params.span)
		var want_pitch := atan2(gf - gb, 6.0) + deg_to_rad(2.0)
		# Beim Startlauf hebt Ziehen die Nase (Höhenruder wirkt erst mit Fahrt)
		if not belly:
			# ab etwa 55 km/h balanciert der Segler auf dem Hauptrad in Startlage und hebt
			# bei 75 bis 80 km/h von selbst ab; Drücken hält ihn am Boden, Ziehen früher
			# Nach der Landung nicht: die Nase bleibt unten, sonst springt der Segler bei
			# Fahrtüberschuss von selbst wieder in die Luft
			if rollout and (motor_running() or ext_force.length() > params.weight() * 0.05):
				rollout = false
			if not rollout:
				want_pitch += deg_to_rad(6.0) * clampf((ias - 13.0) / 7.0, 0.0, 1.0)
			want_pitch += clampf(elevator + elevator_trim, -1.0, 1.0) * deg_to_rad(2.0 if rollout else 6.0) * clampf((ias - 10.0) / 10.0, 0.0, 1.0)
			# weiter geht es nicht: der Sporn bzw. das Heckrad sitzt auf (sonst reißt die
			# Strömung schon beim Rollen ab, besonders beim kräftigen Zug der Winde)
			want_pitch = minf(want_pitch, atan2(gf - gb, 6.0) + TAIL_STRIKE)
		omega.x = (want_bank - bank()) * 2.5
		omega.y = (want_pitch - pitch()) * 2.5
		omega.z *= 0.9
		# steht still (außer ein Seil zieht gerade an)
		stopped = velocity.length() < 0.3 and ext_force.length() < params.weight() * 0.05 and motor_rpm < 0.15
		if stopped:
			rollout = false
			velocity = Vector3.ZERO
			omega = Vector3.ZERO
	else:
		stopped = false


## Steigrate des Geländes unter dem Flugzeug in Bewegungsrichtung (m/s): Am Hang bergauf kommt
## der Boden entgegen, bergab läuft er weg
func ground_rate() -> float:
	var v := Vector2(velocity.x, velocity.z)
	var sp := v.length()
	if sp < 0.5 or not ground_sampler.is_valid():
		return 0.0
	var d := v / sp * 4.0
	var up: float = ground_sampler.call(position.x + d.x, position.z + d.y)
	var dn: float = ground_sampler.call(position.x - d.x, position.z - d.y)
	return (up - dn) / 8.0 * sp


## Ruderausschlag, der einen koordinierten Flug (Faden mittig) ergibt.
## Wird vom Seitenruder-Assistenten und der KI genutzt.
func coordination_rudder() -> float:
	var p := params
	var vd := maxf(tas, 12.0)
	var ph := omega.x * p.span / (2.0 * vd)
	var rh := omega.z * p.span / (2.0 * vd)
	var cl_ref := clampf(cl, 0.0, 1.6)
	var ff := -(p.yaw_da_per_cl * cl_ref * aileron + p.yaw_p_per_cl * cl_ref * ph + p.yaw_r * rh) / p.yaw_dr
	return clampf(ff + 3.0 * beta, -1.0, 1.0)


## Zusätzliches Höhenruder, das ein Kreis mit der aktuellen Querlage gegenüber dem
## Geradeausflug bei gleicher Fahrt braucht (mehr Auftrieb für das Lastvielfache und
## Ausgleich der Nickdämpfung durch die Drehung). Für den Kreisflug-Assistenten.
func turn_elevator() -> float:
	# Bezug ist die getrimmte Fahrt, nicht die aktuelle: sonst gäbe der Assistent bei
	# nachlassender Fahrt mehr Zug und das Flugzeug würde immer langsamer.
	var add := turn_elevator_at(trimmed_ias())
	# Nie über den Anstellwinkel kurz vor dem Schütteln hinaus ziehen
	return clampf(add, 0.0, maxf(elevator_limit() - elevator_trim, 0.0))


## Fahrt (IAS, m/s), auf die das Flugzeug gerade getrimmt ist (Geradeausflug)
func trimmed_ias() -> float:
	var p := params
	var dcm := p.cm_flap_per_dcl * p.flap_at(p.flap_dcl, flap_pos)
	var a_trim := -(p.cm0() + p.cm_de * elevator_trim + dcm) / p.cm_alpha
	var cl1 := clampf((a_trim - p.alpha_for_cl(0.0, flap_pos, 0.0)) * p.cl_alpha, 0.08, 1.4)
	return sqrt(2.0 * p.weight() / (Atmosphere.RHO0 * p.wing_area * cl1))


## Mindestfahrt (IAS, m/s) bei Lastvielfachem n
func stall_ias(n: float) -> float:
	return sqrt(2.0 * n * params.weight() / (Atmosphere.RHO0 * params.wing_area * (params.clmax_at(flap_pos, airbrake) - soil().y)))


## Größter Ruderausschlag (mit Trimmung), der im eingeschwungenen Flug noch unter dem Schütteln bleibt
func elevator_limit() -> float:
	var p := params
	var a_lim := p.alpha_for_cl(p.clmax_at(flap_pos, airbrake) - soil().y, flap_pos, airbrake) - deg_to_rad(2.2)
	# im Kreis braucht derselbe Anstellwinkel mehr Ausschlag (Nickdämpfung durch die Drehung)
	var b := clampf(absf(bank()), 0.0, deg_to_rad(60.0))
	var vt := maxf(tas, 18.0)
	return p.elevator_for_alpha(a_lim, flap_pos, G * tan(b) / vt * sin(b) * p.mean_chord / (2.0 * vt))


## Zug für die jetzige Querlage bei der Fahrt v (IAS)
func turn_elevator_at(v: float) -> float:
	var p := params
	var b := clampf(absf(bank()), 0.0, deg_to_rad(60.0))
	if b < 0.05 or on_ground:
		return 0.0
	var cl1 := clampf(2.0 * p.weight() / (Atmosphere.RHO0 * v * v * p.wing_area), 0.08, 1.4)
	var vt := v * sqrt(Atmosphere.RHO0 / density)
	var n := 1.0 / cos(b)
	var dalpha := cl1 * (n - 1.0) / p.cl_alpha
	var q_hat := G * tan(b) / vt * sin(b) * p.mean_chord / (2.0 * vt)
	return clampf(-(p.cm_alpha * dalpha + p.cm_q * q_hat) / p.cm_de * ASSIST_GAIN, 0.0, 0.8)


const ASSIST_GAIN := 1.1


## Schnappschuss für Flugaufzeichnung / Tests
func snapshot() -> Dictionary:
	return {"t": time, "pos": position, "vel": velocity, "ias": ias, "te": te_vario}
