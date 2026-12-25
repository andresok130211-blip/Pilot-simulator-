extends Node
# Процедурный многослойный звук полёта. Не требует внешних аудиофайлов.
const RATE := 22050.0
var pl: AudioStreamPlayer
var pb: AudioStreamGeneratorPlayback

var thr := 0.0
var eng := 0.0
var spd := 0.0
var warn := false
var on := true
var eng_vol := 1.0
var emg_vol := 1.0
var amb_vol := 0.8
var sys_vol := 0.8

var ph := 0.0
var fan_ph := 0.0
var whine_ph := 0.0
var t := 0.0
var lp := 0.0
var wind_lp := 0.0
var rain_lp := 0.0
var airport_lp := 0.0
var roll_lp := 0.0

var gear_v := 1.0
var flap_v := 0.0
var was_gnd := true
var whine := 0.0
var thump := 0.0
var squeal := 0.0
var roll_level := 0.0
var rain_ambience := 0.0
var wind_ambience := 0.0
var ground_ambience := 0.0
var turbulence := 0.0
var brake_level := 0.0
var reverse_level := 0.0
var click_e := 0.0
var click_f := 1800.0
var boom := 0.0

func boom_now() -> void:
	boom = 1.0

func click(f := 1800.0) -> void:
	click_e = 1.0
	click_f = f

func _ready() -> void:
	pl = AudioStreamPlayer.new()
	var g := AudioStreamGenerator.new()
	g.mix_rate = RATE
	g.buffer_length = 0.25
	pl.stream = g
	add_child(pl)
	pl.play()
	pb = pl.get_stream_playback()

func put(s: Dictionary) -> void:
	thr = clampf(float(s.get("thr", 0.0)), 0.0, 1.0)
	var engines: Array = s.get("eng", [1.0, 1.0])
	if engines.size() >= 2:
		eng = clampf((float(engines[0]) + float(engines[1])) * 0.5, 0.0, 1.5)
	elif engines.size() == 1:
		eng = clampf(float(engines[0]), 0.0, 1.5)
	spd = maxf(0.0, float(s.get("ias", 0.0)))

	var alerts: Array = s.get("alerts", [])
	var warnings: Array = s.get("warnings", [])
	warn = not alerts.is_empty() or not warnings.is_empty()

	var wx: Dictionary = s.get("wx", {})
	rain_ambience = clampf(float(wx.get("rain", 0.0)), 0.0, 1.0)
	wind_ambience = clampf(float(wx.get("spd", 0.0)) / 35.0, 0.0, 1.0)
	turbulence = clampf(float(wx.get("turb", wx.get("turbulence", 0.0))), 0.0, 1.0)

	var g := float(s.get("gear", 1.0))
	var fl := float(s.get("flaps", 0.0))
	if absf(g - gear_v) > 0.0005 or absf(fl - flap_v) > 0.0005:
		whine = 0.32
		click(1250.0 if absf(g - gear_v) > 0.0005 else 1850.0)
	gear_v = g
	flap_v = fl

	var gnd := bool(s.get("onGround", true))
	ground_ambience = 1.0 if gnd else 0.0
	if gnd and not was_gnd:
		thump = 1.0
		squeal = clampf(spd / 90.0, 0.0, 1.0) * 0.7
	was_gnd = gnd

	var raw_brake := float(s.get("brake", s.get("brk", 0.0)))
	brake_level = clampf(raw_brake, 0.0, 1.0)
	reverse_level = clampf(float(s.get("reverse", s.get("rev", 0.0))), 0.0, 1.0)
	var target_roll := clampf(spd / 65.0, 0.0, 1.0) if gnd else 0.0
	roll_level = lerpf(roll_level, target_roll, 0.16)

func _process(d: float) -> void:
	if pb == null:
		return

	whine = maxf(0.0, whine - d)
	thump = maxf(0.0, thump - d * 3.5)
	squeal = maxf(0.0, squeal - d * 1.2)

	var frames := pb.get_frames_available()
	var engine_hz := 34.0 + 74.0 * thr
	var engine_gain := eng * (0.075 + 0.19 * thr) * eng_vol if on else 0.0
	var wind_gain := clampf(spd / 150.0, 0.0, 1.0) * 0.10 * amb_vol if on else 0.0
	var active := 1.0 if on else 0.0

	for i in range(frames):
		var nz := randf() * 2.0 - 1.0
		ph = fmod(ph + engine_hz / RATE, 1.0)
		fan_ph = fmod(fan_ph + (engine_hz * 5.2 + 180.0 * thr) / RATE, 1.0)

		lp += (nz - lp) * (0.035 + 0.12 * thr)
		wind_lp += (nz - wind_lp) * 0.012
		rain_lp += (nz - rain_lp) * 0.20
		airport_lp += (nz - airport_lp) * 0.028
		roll_lp += (nz - roll_lp) * 0.055

		var engine_tone := sin(ph * TAU) * 0.46
		engine_tone += sin(ph * TAU * 2.0 + 0.25) * 0.19
		engine_tone += sin(ph * TAU * 3.0 + 0.7) * 0.085
		var fan_tone := sin(fan_ph * TAU) * 0.055
		var v := (engine_tone + lp * 0.72 + fan_tone) * engine_gain

		if on:
			# Воздушный поток, свист и порывы на скорости.
			var air_hiss := nz - wind_lp
			v += air_hiss * wind_gain * (0.36 + wind_ambience * 0.5)
			v += wind_lp * 0.045 * amb_vol * clampf(spd / 210.0, 0.0, 1.0)
			v += nz * turbulence * 0.018 * amb_vol

			# Дождь и далёкий низкочастотный фон перрона.
			v += (nz - rain_lp) * 0.025 * rain_ambience * amb_vol
			v += (airport_lp * 0.012 + sin(t * TAU * 57.0) * 0.0025) * ground_ambience * amb_vol

			# Шум шин и качение по покрытию, усиливаются при высокой скорости.
			v += (roll_lp * 0.30 + (nz - roll_lp) * 0.12) * roll_level * amb_vol * 0.11
			v += (nz - roll_lp) * brake_level * roll_level * sys_vol * 0.035
			# Низкий тон реверса — только если симулятор передал такой параметр.
			if reverse_level > 0.01:
				v += sin(ph * TAU * 0.72) * reverse_level * engine_gain * 0.28

		# Электромоторы шасси/закрылков и короткий щелчок переключения.
		if whine > 0.0:
			whine_ph = fmod(whine_ph + (390.0 + 210.0 * gear_v + 110.0 * flap_v) / RATE, 1.0)
			v += sin(whine_ph * TAU) * 0.045 * minf(1.0, whine * 3.2) * sys_vol * active
			v += nz * 0.008 * minf(1.0, whine * 3.2) * sys_vol * active

		if thump > 0.0:
			v += (sin(thump * 55.0 * TAU * 0.02) * 0.5 + lp * 0.6) * thump * 0.42 * emg_vol * active
		if squeal > 0.0:
			v += sin(fmod(t * 1400.0, 1.0) * TAU) * 0.035 * squeal * emg_vol * active

		if warn and on:
			var pulse := fmod(t * 2.5, 1.0) < 0.5
			if pulse:
				v += sin(fmod(t * 880.0, 1.0) * TAU) * 0.045 * emg_vol

		if click_e > 0.001:
			click_e *= 0.9965
			v += (nz * 0.45 + sin(fmod(t * click_f, 1.0) * TAU) * 0.65) * click_e * 0.12 * sys_vol

		if boom > 0.001:
			boom *= 0.99992
			v += (lp * 1.4 + sin(fmod(t * 38.0, 1.0) * TAU) * 0.6) * boom * 0.6 * emg_vol * active

		t += 1.0 / RATE
		v = clampf(v, -0.92, 0.92)
		pb.push_frame(Vector2(v, v))
