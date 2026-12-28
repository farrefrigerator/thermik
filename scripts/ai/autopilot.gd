class_name Autopilot
extends RefCounted
## Niedrige Regelungsebene: hält Querneigung und Fahrt über die normalen Ruder.
## Die KI-Piloten (und Tests) fliegen damit "von Hand", also unter denselben
## physikalischen Bedingungen wie der Spieler.

var model: FlightModel
var polar: Polar
var target_bank := 0.0        # rad, positiv = rechts
var target_ias := 27.0        # m/s
var target_flap := -1         # -1 = automatisch nach Polare
var target_airbrake := 0.0
var target_vs := NAN          # gesetzt = Abfangbogen: Höhenruder regelt die Sinkrate statt der Fahrt
var target_pitch := NAN       # gesetzt = Höhenruder hält diese Längsneigung (rad), z. B. im Windenstart
var max_aileron := 1.0
var roll_gain := 3.0
var speed_gain := 1.0         # schlechtere Piloten: kleinere Werte = träger
var kp_speed := 0.08
var kd_speed := 0.25
var k_gamma := 0.35

var _speed_int := 0.0
var _bank_int := 0.0
var _ias_cmd := NAN           # sanft nachgeführte Sollfahrt (wie ein Pilot: kein Hochreißen)
var _prev_ias := NAN


func _init(m: FlightModel, pol: Polar = null) -> void:
	model = m
	polar = pol if pol != null else Polar.new(m.params)


func update(dt: float) -> void:
	var m := model
	var p := m.params
	var bank := m.bank()
	var err := wrapf(target_bank - bank, -PI, PI)
	# I-Anteil gleicht die Übersteuerungstendenz im Kreis aus
	_bank_int = clampf(_bank_int + err * dt * 1.0, -0.25, 0.25)
	m.cmd_aileron = clampf(roll_gain * err + _bank_int - 1.2 * m.omega.x, -max_aileron, max_aileron)

	if target_flap < 0:
		m.cmd_flap = polar.best_flap(target_ias) if p.has_flaps else p.neutral_flap
	else:
		m.cmd_flap = target_flap

	# Sollfahrt mit begrenzter Änderungsrate nachführen (etwa 5 km/h pro Sekunde)
	if is_nan(_ias_cmd):
		_ias_cmd = m.ias
	_ias_cmd = move_toward(_ias_cmd, target_ias, 1.4 * dt)
	var v_cmd := _ias_cmd

	# Vorsteuerung: benötigter Auftriebsbeiwert für die Sollfahrt in dieser Querlage
	var cb := maxf(cos(bank), 0.35)
	var n := 1.0 / cb
	var q := 0.5 * Atmosphere.RHO0 * maxf(v_cmd, 10.0) * maxf(v_cmd, 10.0)
	var cl_req := minf(n * p.weight() / (q * p.wing_area), p.clmax_at(m.flap_pos, m.airbrake) * 0.92)
	var a_req := p.alpha_for_cl(cl_req, m.flap_pos, m.airbrake)
	var vt := maxf(m.tas, 12.0)
	var turn_rate := G_ACC * tan(clampf(bank, -1.2, 1.2)) / vt
	var q_hat := turn_rate * sin(bank) * p.mean_chord / (2.0 * vt)
	var de_ff := p.elevator_for_alpha(a_req, m.flap_pos, q_hat)

	# Fahrtregler (PID)
	var e := m.ias - v_cmd
	var dv := 0.0
	if not is_nan(_prev_ias) and dt > 0.0:
		dv = (m.ias - _prev_ias) / dt
	_prev_ias = m.ias
	_speed_int = clampf(_speed_int + e * dt * 0.004 * speed_gain, -0.3, 0.3)
	# Regler sind auf eine Ruderwirkung von 0,16 abgestimmt: Rückführung entsprechend skalieren
	var ks := 0.16 / p.cm_de
	var de := de_ff + ((kp_speed * e + kd_speed * dv) * speed_gain + _speed_int) * ks
	# Bahnwinkel dämpfen: verhindert Hochziehen und Wegtauchen bei Fahrtänderungen
	# Bahnwinkel relativ zur Luft (in der Thermik steigt man, ohne die Nase hochzunehmen)
	var va := m.velocity - m.air_velocity
	var gamma := asin(clampf(va.y / maxf(va.length(), 1.0), -1.0, 1.0))
	de -= k_gamma * (gamma + 0.03) * ks
	# Überziehschutz
	var a_max := p.alpha_for_cl(p.clmax_at(m.flap_pos, m.airbrake) * 0.9, m.flap_pos, m.airbrake)
	if m.alpha > a_max:
		de -= 4.0 * (m.alpha - a_max) * ks
	if not is_nan(target_vs):
		_speed_int = 0.0
		de = p.elevator_for_alpha(m.alpha, m.flap_pos) + (0.12 * (target_vs - m.velocity.y) - 0.5 * m.omega.y) * ks
	if not is_nan(target_pitch):
		_speed_int = 0.0
		var pe := target_pitch - m.pitch()
		de = p.elevator_for_alpha(m.alpha, m.flap_pos) + (2.5 * pe - 1.0 * m.omega.y) * ks
		if m.on_ground:
			de = clampf(pe * 10.0, -0.3, 1.0)
	m.cmd_elevator = clampf(de - m.elevator_trim, -1.0, 1.0)
	m.cmd_rudder = m.coordination_rudder()
	m.cmd_airbrake = target_airbrake


const G_ACC := 9.80665


## Querneigung, um auf einen Kurs (Grad) einzudrehen
func bank_for_heading(target_heading_deg: float, max_bank_deg: float = 35.0) -> float:
	var err := wrapf(target_heading_deg - model.track_deg(), -180.0, 180.0)
	return deg_to_rad(clampf(err * 1.2, -max_bank_deg, max_bank_deg))


func reset_integrators() -> void:
	_speed_int = 0.0
	_bank_int = 0.0
	_prev_ias = NAN
	_ias_cmd = NAN
