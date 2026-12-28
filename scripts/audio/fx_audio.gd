class_name FxAudio
extends Node
## Geräusche, synthetisch erzeugt (keine Tondateien, wie beim Variometer):
## Schleppmotor, Windenseil, Ausklinken, Fahrwerksmotor, Aufsetzen und Rollen,
## Regen auf der Haube, Abrissschütteln. Die Pegel setzt das Spiel in jedem Bild.

const RATE := 22050.0

var engine := 0.0        ## Schleppflugzeug: Lautstärke 0..1 (nach Entfernung)
var engine_rpm := 1.0    ## Drehzahl relativ
var winch := 0.0         ## eigenes Windenseil: Lautstärke 0..1
var winch_speed := 0.0   ## m/s Seileinzug (Tonhöhe)
var gear_motor := false  ## Fahrwerk fährt
var roll := 0.0          ## Rollgeschwindigkeit am Boden (m/s)
var rain := 0.0          ## Regen 0..1
var buffet := 0.0        ## Strömungsabriss 0..1
var flyby := 0.0        ## Vorbeiflug, gehört vom Boden: Pegel 0..1
var flyby_pitch := 1.0   ## Tonhöhe (Fahrt und Doppler)
var muted := false

var _player: AudioStreamPlayer
var _pb: AudioStreamGeneratorPlayback
var _rng := RandomNumberGenerator.new()
var _ph_e := 0.0
var _ph_w := 0.0
var _ph_g := 0.0
var _ph_b := 0.0
var _lp_roll := 0.0
var _lp_rain := 0.0
var _hp_prev := 0.0
var _click := 0.0
var _squelch := 0.0
var _thump := 0.0
var _ph_t := 0.0
var _s_eng := 0.0
var _s_win := 0.0
var _s_roll := 0.0
var _s_rain := 0.0
var _s_buf := 0.0
var _s_gear := 0.0
var _s_fly := 0.0
var _s_flp := 1.0
var _fb1 := 0.0
var _fb2 := 0.0
var _fb3 := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.12
	_player = AudioStreamPlayer.new()
	_player.stream = gen
	add_child(_player)
	_player.play()
	_pb = _player.get_stream_playback()


## Kurzes Klacken (Ausklinken)
func click() -> void:
	_click = 1.0


## Rauschen beim Öffnen des Funkkanals
func squelch() -> void:
	_squelch = 1.0


## Dumpfer Schlag (Aufsetzen), Stärke nach Sinkrate
func thump(strength: float) -> void:
	_thump = clampf(strength, 0.2, 1.0)


func _process(_dt: float) -> void:
	if _pb == null:
		return
	var n := _pb.get_frames_available()
	if n <= 0:
		return
	var vol := float(Settings.get_opt("master_volume", 0.8)) * float(Settings.get_opt("fx_volume", 0.7))
	if muted:
		vol = 0.0
	var t_roll := clampf(roll / 25.0, 0.0, 1.0)
	var t_gear := 1.0 if gear_motor else 0.0
	const K := 0.0008
	var buf := PackedVector2Array()
	buf.resize(n)
	var f_e := 88.0 * engine_rpm
	var f_w := 260.0 + winch_speed * 22.0
	for i in n:
		_s_eng += (engine - _s_eng) * K
		_s_win += (winch - _s_win) * K
		_s_roll += (t_roll - _s_roll) * K
		_s_rain += (rain - _s_rain) * K
		_s_buf += (buffet - _s_buf) * K
		_s_gear += (t_gear - _s_gear) * K
		var noise := _rng.randf_range(-1.0, 1.0)
		var s := 0.0
		# Motor: Sägezahn mit Oberton, Propellerschlag als Schwebung
		_ph_e = fmod(_ph_e + f_e / RATE, 1.0)
		_ph_b = fmod(_ph_b + f_e * 0.5 / RATE, 1.0)
		var saw := 2.0 * _ph_e - 1.0
		s += (saw * 0.6 + sin(_ph_e * TAU * 2.0) * 0.3) * (0.75 + 0.25 * sin(_ph_b * TAU)) * 0.22 * _s_eng
		# Windenseil: Singen mit Rauschen
		_ph_w = fmod(_ph_w + f_w / RATE, 1.0)
		s += (sin(_ph_w * TAU) * 0.5 + noise * 0.3) * 0.12 * _s_win
		# Fahrwerksmotor: Summen
		_ph_g = fmod(_ph_g + 170.0 / RATE, 1.0)
		s += (1.0 if _ph_g < 0.5 else -1.0) * 0.05 * _s_gear
		# Rollen: tiefes, gefiltertes Rauschen mit Stößen
		_lp_roll += (noise - _lp_roll) * 0.02
		s += _lp_roll * 1.6 * _s_roll * (1.0 + (2.0 if _rng.randf() < 0.0004 else 0.0))
		# Regen: hohes Rauschen (Hochpass)
		var hp := noise - _hp_prev
		_hp_prev = noise
		_lp_rain += (hp - _lp_rain) * 0.6
		s += _lp_rain * 0.18 * _s_rain
		# Abrissschütteln: Rauschen mit 14 Hz Takt
		_ph_t = fmod(_ph_t + 14.0 / RATE, 1.0)
		s += _lp_roll * 2.5 * _s_buf * (0.5 + 0.5 * sin(_ph_t * TAU))
		# Vorbeizischen: Rauschen durch ein Bandfilter, dessen Mitte mit Fahrt und Doppler wandert,
		# dazu ein leises Pfeifen der Spalte
		_s_fly += (flyby - _s_fly) * K * 4.0
		_s_flp += (flyby_pitch - _s_flp) * K * 6.0
		if _s_fly > 0.0005:
			var w := 0.30 * _s_flp
			_fb1 += w * _fb2
			_fb2 += w * (noise - _fb1 - 0.55 * _fb2)
			_fb3 += w * 3.2 * (noise * 0.5 - _fb3)
			s += (_fb2 * 0.62 + _fb3 * 0.35) * _s_fly
		# Ereignisse
		if _click > 0.001:
			s += noise * _click * 0.5
			_click *= 0.9985
		if _squelch > 0.001:
			s += _lp_rain * _squelch * 0.22
			_squelch *= 0.9996 if _squelch > 0.35 else 0.997
		if _thump > 0.001:
			s += sin(float(i) / RATE * TAU * 55.0) * _thump * 0.8 + noise * _thump * 0.15
			_thump *= 0.9993
		var o := clampf(s * vol, -1.0, 1.0)
		buf[i] = Vector2(o, o)
	_pb.push_buffer(buf)
