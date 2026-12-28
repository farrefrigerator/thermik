class_name VarioAudio
extends Node
## Akustisches Variometer und Fahrtgeräusch, synthetisch erzeugt (kein Asset nötig).
##
## Steigen: piepsender Ton, Tonhöhe und Pieptakt steigen mit dem Steigen.
## Sinken (abschaltbar): tiefer, durchgehender, leiser Ton ab -2 m/s.
## Fahrtgeräusch: gefiltertes Rauschen, lauter und heller mit der Fahrt;
## Bremsklappen erzeugen Rumpeln, Strömungsabriss ein Schütteln.

const RATE := 22050.0

var vario := 0.0            ## TE-Steigen (m/s), wird vom Spiel gesetzt
var airspeed := 0.0         ## m/s
var airbrake := 0.0
var stall := 0.0
var enabled := true
var muted := false
var stf_mode := false       ## Geradeausflug: Ton zeigt die Abweichung von der Sollfahrt
var stf_delta := 0.0        ## Fahrt minus Sollfahrt (m/s), + = zu schnell
var gear_warn := false      ## Fahrwerkswarnung: schnelles, hohes Piepen
var _ph_wh := 0.0
var _s_amp := 0.0
var _s_rum := 0.0
var _s_wh := 0.0
var _cue: Array = []        ## Signaltöne [Frequenz, Dauer] nacheinander (Wendepunkt, Countdown)
var _cue_t := 0.0


## Signalton abspielen: Liste aus [Frequenz Hz, Dauer s], 0 Hz = Pause
func cue(seq: Array) -> void:
	_cue = seq.duplicate(true)
	_cue_t = 0.0

var _vario_player: AudioStreamPlayer
var _wind_player: AudioStreamPlayer
var _vario_pb: AudioStreamGeneratorPlayback
var _wind_pb: AudioStreamGeneratorPlayback
var _phase := 0.0
var _beep_phase := 0.0
var _freq := 600.0
var _amp := 0.0
var _lp := 0.0
var _lp2 := 0.0
var _rumble := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	# Fahrtgeräusch, Vario, Motor und Signale zusammen dürfen nicht übersteuern
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, lim)
	_vario_player = _make_player(0.12)
	_wind_player = _make_player(0.3)   # Rauschen darf nachhängen: Ruckler reißen keine Lücken hinein
	_vario_pb = _vario_player.get_stream_playback()
	_wind_pb = _wind_player.get_stream_playback()


func _make_player(buffer: float) -> AudioStreamPlayer:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = buffer
	var p := AudioStreamPlayer.new()
	p.stream = gen
	add_child(p)
	p.play()
	return p


func _process(_dt: float) -> void:
	var master: float = Settings.get_opt("master_volume", 0.8)
	var vv: float = Settings.get_opt("vario_volume", 0.8) * master
	var wv: float = Settings.get_opt("wind_volume", 0.6) * master
	if muted:
		vv = 0.0
		wv = 0.0
	_fill_vario(vv if enabled else 0.0)
	_fill_wind(wv)


func _fill_vario(volume: float) -> void:
	var n := _vario_pb.get_frames_available()
	if n <= 0:
		return
	var v := clampf(vario, -10.0, 10.0)
	var sink_tone: bool = Settings.get_opt("vario_sink_tone", true)
	var target_freq := 600.0
	var target_amp := 0.0
	var beep_rate := 0.0     # Pieps pro Sekunde, 0 = Dauerton
	if stf_mode and v < 1.5:
		# Sollfahrtgeber: zu schnell = piepen (ziehen), zu langsam = tiefer Ton (drücken),
		# im Bereich ±8 km/h still
		var d := clampf(stf_delta, -15.0, 15.0)
		if d > 2.2:
			target_freq = 620.0 + 40.0 * d
			beep_rate = 2.0 + 0.4 * d
			target_amp = 0.22
		elif d < -2.2:
			target_freq = 300.0 + 6.0 * d
			target_amp = 0.12
	elif v > 0.1:
		target_freq = 580.0 + 135.0 * v
		beep_rate = 1.6 + 1.1 * v
		target_amp = 0.32
	elif v < -2.0 and sink_tone:
		target_freq = maxf(330.0 + 32.0 * (v + 2.0), 170.0)
		target_amp = 0.13
	if gear_warn:
		target_freq = 1500.0
		beep_rate = 5.0
		target_amp = 0.25
	var cueing := false
	if not _cue.is_empty():
		_cue_t += float(n) / RATE
		while not _cue.is_empty() and _cue_t > float(_cue[0][1]):
			_cue_t -= float(_cue[0][1])
			_cue.pop_front()
		if not _cue.is_empty():
			cueing = true
			target_freq = float(_cue[0][0])
			target_amp = 0.3 if target_freq > 0.0 else 0.0
			beep_rate = 0.0
			if target_freq <= 0.0:
				target_freq = _freq
	var buf := PackedVector2Array()
	buf.resize(n)
	for i in n:
		_freq += (target_freq - _freq) * (0.05 if gear_warn or cueing else 0.0015)
		_phase = fmod(_phase + _freq / RATE, 1.0)
		var gate := 1.0
		if beep_rate > 0.0:
			_beep_phase = fmod(_beep_phase + beep_rate / RATE, 1.0)
			# Pieps etwa 55 % an, weiche Flanken gegen Knacken
			gate = smoothstep(0.0, 0.03, _beep_phase) * (1.0 - smoothstep(0.52, 0.58, _beep_phase))
		_amp += (target_amp * gate - _amp) * (0.02 if cueing else 0.004)
		var s := sin(_phase * TAU) * 0.8 + sin(_phase * TAU * 2.0) * 0.15 + sin(_phase * TAU * 3.0) * 0.05
		var o := s * _amp * volume
		buf[i] = Vector2(o, o)
	_vario_pb.push_buffer(buf)


func _fill_wind(volume: float) -> void:
	var n := _wind_pb.get_frames_available()
	if n > 0:
		_wind_pb.push_buffer(wind_samples(n, volume))


## Fahrtgeräusch: lauter (etwa mit dem Quadrat) und heller mit der Fahrt, dazu ein leises
## Pfeifen (Haubenspalt). Glatt bis über VNE: keine Einzelstöße, Pegel gleiten statt zu
## springen, und oben begrenzt eine weiche Kennlinie statt hartem Abschneiden. Alles drei
## hört man sonst als Knistern.
func wind_samples(n: int, volume: float) -> PackedVector2Array:
	var v := clampf(airspeed / 45.0, 0.0, 2.0)
	var amp := pow(v, 2.2) * 0.65 * volume
	var cut := clampf(0.02 + v * 0.11, 0.01, 0.3)
	var rum_amp := (airbrake * v * 1.35 + stall * 0.9) * volume
	var whistle := clampf((airspeed - 35.0) / 25.0, 0.0, 1.0) * 0.035 * volume
	var f_wh := 700.0 + airspeed * 9.0
	var buf := PackedVector2Array()
	buf.resize(n)
	for i in n:
		var w := _rng.randf_range(-1.0, 1.0)
		_s_amp += (amp - _s_amp) * 0.0006
		_s_rum += (rum_amp - _s_rum) * 0.0006
		_s_wh += (whistle - _s_wh) * 0.0006
		_lp += (w - _lp) * cut
		_lp2 += (_lp - _lp2) * cut
		_rumble += (w - _rumble) * 0.006
		_ph_wh = fmod(_ph_wh + f_wh / RATE, 1.0)
		var o := _lp2 * _s_amp + _rumble * _s_rum + sin(_ph_wh * TAU) * _s_wh
		o = 0.7 * tanh(o / 0.7)
		buf[i] = Vector2(o * 0.97, o)
	return buf
