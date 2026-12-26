extends Node
# Процедурный многослойный звук полёта. Не требует внешних аудиофайлов.
const RATE := 22050.0
var pl: AudioStreamPlayer
var pb: AudioStreamGeneratorPlayback

var thr := 0.0
var eng := 0.0
var spd := 0.0
var warn := false
var alarm_mode := ""
var alarm_clock := 0.0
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
var thunder_ambience := 0.0
var thunder_clock := 0.0
var thunder_next := 24.0
var thunder_envelope := 0.0
var thunder_crack := 0.0
var thunder_lp := 0.0
var thunder_phase := 0.0
var ground_ambience := 0.0
var turbulence := 0.0
var brake_level := 0.0
var reverse_level := 0.0
var click_e := 0.0
var click_f := 1800.0
var boom := 0.0
var airport_mix := 0.0
var apu_target := 0.0
var apu_mix := 0.0
var starter_level := 0.0
var shutdown_level := 0.0
var starter_ph := 0.0
var apu_ph := 0.0
var electric_ph := 0.0
var radio_envelope := 0.0
var radio_freq := 1450.0
# Негромкий двухтональный сигнал системы объявлений аэропорта.
var pa_clock := 0.0
var pa_envelope := 0.0
# Дальний низкочастотный гул стоянки и наземного оборудования.
var apron_engine_ph := 0.0
var apron_generator_ph := 0.0

func boom_now() -> void:
	boom = 1.0

func click(f := 1800.0) -> void:
	click_e = 1.0
	click_f = f

func radio_chirp(transmit := false) -> void:
	radio_envelope = 1.0
	radio_freq = 1720.0 if transmit else 1320.0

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
	var engines = s.get("eng", [1.0, 1.0])
	var previous_eng := eng
	if engines.size() >= 2:
		eng = clampf((float(engines[0]) + float(engines[1])) * 0.5, 0.0, 1.5)
	elif engines.size() == 1:
		eng = clampf(float(engines[0]), 0.0, 1.5)
	if previous_eng < 0.035 and eng > 0.08:
		starter_level = 1.0
	elif previous_eng > 0.08 and eng < 0.035:
		shutdown_level = 0.65
	spd = maxf(0.0, float(s.get("ias", 0.0)))

	var alerts: Array = s.get("alerts", [])
	var warnings: Array = s.get("warnings", [])
	var next_alarm := ""
	for item in alerts:
		var alert_text := str(item).to_lower()
		if alert_text.contains("fire") or alert_text.contains("пожар") or alert_text.contains("smoke") or alert_text.contains("дым"):
			next_alarm = "fire"
			break
	if next_alarm == "":
		var fire_state: Variant = s.get("fire")
		if fire_state is Dictionary and int(fire_state.get("side", -1)) >= 0 and not bool(fire_state.get("ext", false)):
			next_alarm = "fire"
		elif warnings.has("fire") or warnings.has("smoke"):
			next_alarm = "fire"
	if next_alarm == "":
		for item in alerts:
			var alert_text := str(item).to_lower()
			if alert_text.contains("tcas") or alert_text.contains("traffic") or alert_text.contains("сближение"):
				next_alarm = "tcas"
				break
	if next_alarm == "":
		if warnings.has("pullup") or warnings.has("terrain") or warnings.has("sink"):
			next_alarm = "gpws"
		elif warnings.has("stall"):
			next_alarm = "stall"
		elif warnings.has("over"):
			next_alarm = "overspeed"
		elif warnings.has("gear") or warnings.has("flaps"):
			next_alarm = "gear"
		elif warnings.has("fuel0") or warnings.has("lowfuel") or warnings.has("fuelpump"):
			next_alarm = "fuel"
		elif warnings.has("elec"):
			next_alarm = "elec"
		elif warnings.has("hydpress"):
			next_alarm = "hyd"
		elif warnings.has("bleed") or warnings.has("cabin_alt"):
			next_alarm = "cabin"
		elif warnings.has("tcas") or warnings.has("traffic") or warnings.has("ra"):
			next_alarm = "tcas"
		elif not alerts.is_empty():
			next_alarm = "master"
		elif not warnings.is_empty():
			next_alarm = "caution"
	if next_alarm != alarm_mode:
		alarm_mode = next_alarm
		alarm_clock = 0.0
	warn = alarm_mode != ""

	var wx: Dictionary = s.get("wx", {})
	rain_ambience = clampf(float(wx.get("rain", 0.0)), 0.0, 1.0)
	wind_ambience = clampf(float(wx.get("spd", 0.0)) / 35.0, 0.0, 1.0)
	thunder_ambience = maxf(clampf(float(wx.get("storm", 0.0)), 0.0, 1.0), clampf((rain_ambience - 0.78) / 0.22, 0.0, 1.0))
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
	apu_target = 1.0 if gnd and (eng < 0.08 or bool(s.get("apu", false))) else 0.0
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

	alarm_clock += d if on and warn else 0.0
	whine = maxf(0.0, whine - d)
	thump = maxf(0.0, thump - d * 3.5)
	squeal = maxf(0.0, squeal - d * 1.2)
	starter_level = maxf(0.0, starter_level - d * 1.45)
	shutdown_level = maxf(0.0, shutdown_level - d * 1.8)
	apu_mix = move_toward(apu_mix, apu_target, d * 0.8)
	radio_envelope = maxf(0.0, radio_envelope - d * 5.0)
	if on and ground_ambience > 0.5 and airport_mix > 0.72:
		pa_clock += d
		if pa_clock >= 48.0:
			pa_clock = 0.0
			pa_envelope = 0.72
	else:
		pa_clock = minf(pa_clock, 32.0)
	pa_envelope = maxf(0.0, pa_envelope - d * 2.5) if on else 0.0
	thunder_envelope = maxf(0.0, thunder_envelope - d * 0.11)
	thunder_crack = maxf(0.0, thunder_crack - d * 7.0)
	if on and thunder_ambience > 0.55:
		thunder_clock += d
		if thunder_clock >= thunder_next:
			thunder_clock = 0.0
			thunder_next = randf_range(18.0, 34.0)
			thunder_envelope = thunder_ambience * randf_range(0.65, 1.0)
			thunder_crack = thunder_ambience * randf_range(0.55, 0.9)
	else:
		thunder_clock = minf(thunder_clock, 12.0)

	var frames := pb.get_frames_available()
	var engine_hz := 34.0 + 74.0 * thr
	var engine_gain := eng * (0.075 + 0.19 * thr) * eng_vol if on else 0.0
	var wind_gain := clampf(spd / 150.0, 0.0, 1.0) * 0.10 * amb_vol if on else 0.0
	var active := 1.0 if on else 0.0

	for i in range(frames):
		var nz := randf() * 2.0 - 1.0
		ph = fmod(ph + engine_hz / RATE, 1.0)
		fan_ph = fmod(fan_ph + (engine_hz * 5.2 + 180.0 * thr) / RATE, 1.0)
		starter_ph = fmod(starter_ph + (260.0 + 620.0 * (1.0 - starter_level)) / RATE, 1.0)
		apu_ph = fmod(apu_ph + 49.0 / RATE, 1.0)
		electric_ph = fmod(electric_ph + 96.0 / RATE, 1.0)
		var ramp_hz := 43.0 + 5.0 * sin(t * TAU * 0.055)
		apron_engine_ph = fmod(apron_engine_ph + ramp_hz / RATE, 1.0)
		apron_generator_ph = fmod(apron_generator_ph + 71.0 / RATE, 1.0)
		thunder_phase = fmod(thunder_phase + (29.0 + 4.0 * sin(t * 0.7)) / RATE, 1.0)
		thunder_lp += (nz - thunder_lp) * 0.0025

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

			# Дождь, атмосфера аэропорта и мягкий шум терминала вблизи перрона.
			v += (nz - rain_lp) * 0.025 * rain_ambience * amb_vol
			# Низкий дальний раскат грозы: короткая атака и длинное затухающее эхо.
			if thunder_envelope > 0.001:
				var thunder_rumble := sin(thunder_phase * TAU) * 0.58 + thunder_lp * 0.72
				v += thunder_rumble * thunder_envelope * 0.065 * amb_vol
			if thunder_crack > 0.001:
				v += (nz * 0.72 + sin(fmod(t * 118.0, 1.0) * TAU) * 0.28) * thunder_crack * 0.032 * amb_vol
			v += (airport_lp * 0.012 + sin(t * TAU * 57.0) * 0.0025) * ground_ambience * amb_vol
			var apron_gain := clampf(airport_mix, 0.0, 1.0) * amb_vol
			v += (nz - airport_lp) * apron_gain * 0.018
			v += sin(t * TAU * 0.43) * apron_gain * 0.0035
			# Тихий дальний гул вспомогательных двигателей и наземных генераторов.
			# Он слышен только рядом с аэропортом и не заглушает звук самолёта.
			var ramp_motor := sin(apron_engine_ph * TAU) * 0.42
			ramp_motor += sin(apron_engine_ph * TAU * 2.0 + 0.35) * 0.17
			ramp_motor += sin(apron_engine_ph * TAU * 3.0 + 0.8) * 0.06
			v += ramp_motor * apron_gain * 0.006
			v += (sin(apron_generator_ph * TAU) * 0.55 + sin(apron_generator_ph * TAU * 2.0) * 0.18) * apron_gain * 0.0028
			# Мягкий фон голосов и движения пассажиров у терминала — только как дальний шум.
			v += airport_lp * apron_gain * 0.0045
			v += sin(electric_ph * TAU) * 0.0035 * sys_vol * active
			v += (sin(apu_ph * TAU) * 0.60 + sin(apu_ph * TAU * 2.0) * 0.22 + nz * 0.18) * apu_mix * 0.025 * eng_vol * active

			# Шум шин и качение по покрытию, усиливаются при высокой скорости.
			v += (roll_lp * 0.30 + (nz - roll_lp) * 0.12) * roll_level * amb_vol * 0.11
			v += (nz - roll_lp) * brake_level * roll_level * sys_vol * 0.035
			# Низкий тон реверса — только если симулятор передал такой параметр.
			if reverse_level > 0.01:
				v += sin(ph * TAU * 0.72) * reverse_level * engine_gain * 0.28

		# Звук стартера, раскрутки турбины и затухания после выключения двигателей.
		if starter_level > 0.001:
			v += (sin(starter_ph * TAU) * 0.55 + nz * 0.28) * starter_level * 0.045 * eng_vol * active
		if shutdown_level > 0.001:
			v += (sin(ph * TAU * 0.38) * 0.45 + lp * 0.35) * shutdown_level * 0.035 * eng_vol * active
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
			var alarm_t := alarm_clock + float(i) / RATE
			var beat := fposmod(alarm_t, 1.0)
			var pulse := 0.0
			var alarm_hz := 880.0
			match alarm_mode:
				"gpws":
					pulse = 1.0 if beat < 0.19 or (beat > 0.28 and beat < 0.47) else 0.0
					alarm_hz = 920.0 + 180.0 * sin(alarm_t * TAU * 1.7)
				"stall":
					pulse = 1.0 if fposmod(alarm_t, 0.30) < 0.17 else 0.0
					alarm_hz = 1480.0 if int(alarm_t / 0.15) % 2 == 0 else 1860.0
				"fire":
					pulse = 1.0 if beat < 0.12 or (beat > 0.22 and beat < 0.34) or (beat > 0.46 and beat < 0.58) else 0.0
					alarm_hz = 1120.0
				"overspeed":
					pulse = 1.0 if fposmod(alarm_t, 0.72) < 0.24 else 0.0
					alarm_hz = 1040.0
				"gear":
					pulse = 1.0 if fposmod(alarm_t, 1.2) < 0.18 else 0.0
					alarm_hz = 760.0
				"hyd":
					pulse = 1.0 if beat < 0.16 or (beat > 0.3 and beat < 0.46) else 0.0
					alarm_hz = 820.0
				"cabin":
					pulse = 1.0 if beat < 0.12 or (beat > 0.2 and beat < 0.32) or (beat > 0.4 and beat < 0.52) else 0.0
					alarm_hz = 1080.0
				"elec":
					pulse = 1.0 if fposmod(alarm_t, 0.9) < 0.5 else 0.0
					alarm_hz = 560.0
				"fuel":
					pulse = 1.0 if beat < 0.11 or (beat > 0.2 and beat < 0.34) else 0.0
					alarm_hz = 680.0
				"tcas":
					pulse = 1.0 if fposmod(alarm_t, 0.42) < 0.12 else 0.0
					alarm_hz = 980.0 if int(alarm_t / 0.21) % 2 == 0 else 740.0
				"master":
					pulse = 1.0 if alarm_t < 0.24 or (alarm_t > 0.38 and alarm_t < 0.62) else 0.0
					alarm_hz = 880.0 if alarm_t < 0.24 else 660.0
				"caution":
					pulse = 1.0 if alarm_t < 0.32 else 0.0
					alarm_hz = 720.0
			if pulse > 0.0:
				v += (sin(fposmod(alarm_t * alarm_hz, 1.0) * TAU) * 0.78 + sin(fposmod(alarm_t * alarm_hz * 2.01, 1.0) * TAU) * 0.22) * pulse * 0.038 * emg_vol

		if click_e > 0.001:
			click_e *= 0.9965
			v += (nz * 0.45 + sin(fmod(t * click_f, 1.0) * TAU) * 0.65) * click_e * 0.12 * sys_vol
		if radio_envelope > 0.001:
			v += ((nz - wind_lp) * 0.62 + sin(fmod(t * radio_freq, 1.0) * TAU) * 0.38) * radio_envelope * 0.085 * sys_vol
		# Два мягких коротких тона на фоне терминальной атмосферы.
		if pa_envelope > 0.001:
			var pa_hz := 880.0 if pa_envelope > 0.36 else 660.0
			v += sin(fmod(t * pa_hz, 1.0) * TAU) * pa_envelope * 0.012 * amb_vol

		if boom > 0.001:
			boom *= 0.99992
			v += (lp * 1.4 + sin(fmod(t * 38.0, 1.0) * TAU) * 0.6) * boom * 0.6 * emg_vol * active

		t += 1.0 / RATE
		v = clampf(v, -0.92, 0.92)
		pb.push_frame(Vector2(v, v))
