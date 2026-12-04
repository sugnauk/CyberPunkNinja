extends Node
## Procedural sound for Skyline Ronin: everything is synthesised at startup, with no audio files.
## Energy katana swings, metallic impacts, the parry clang, dive booms, dashes, footsteps on
## steel, a wall-run friction loop and rushing wind that follow your speed, a city hum, and an
## electronic beat with a Japanese pentatonic line for combat waves.

const RATE := 22050

var streams := {}
var players: Array = []
var next_player := 0
var wind: AudioStreamPlayer
var friction: AudioStreamPlayer
var hum: AudioStreamPlayer
var music: AudioStreamPlayer
var rng := RandomNumberGenerator.new()
var music_on := false
var speed_amount := 0.0   # 0..1, set by the player
var wall_amount := 0.0    # 0..1 while wall-running


func _ready() -> void:
	rng.seed = 23
	for i in 24:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	_build()
	wind = _loop_player("wind", -40.0)
	friction = _loop_player("friction", -60.0)
	hum = _loop_player("hum", -20.0)
	music = _loop_player("beat", -80.0)


func _process(delta: float) -> void:
	music.volume_db = move_toward(music.volume_db, -9.0 if music_on else -80.0, 30.0 * delta)
	wind.volume_db = lerpf(-40.0, -6.0, clampf(speed_amount, 0.0, 1.0))
	wind.pitch_scale = lerpf(0.8, 1.4, clampf(speed_amount, 0.0, 1.0))
	friction.volume_db = move_toward(friction.volume_db, lerpf(-60.0, -10.0, wall_amount), 200.0 * delta)


func play(sound: String, vol_db: float = 0.0, pitch_var: float = 0.06, pitch: float = 1.0) -> void:
	if not streams.has(sound):
		return
	var p: AudioStreamPlayer = players[next_player]
	next_player = (next_player + 1) % players.size()
	p.stream = streams[sound]
	p.volume_db = vol_db
	p.pitch_scale = pitch * (1.0 + rng.randf_range(-pitch_var, pitch_var))
	p.play()


func _loop_player(sound: String, vol: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = streams[sound]
	p.volume_db = vol
	add_child(p)
	p.play()
	return p


# ======================================================================
func _build() -> void:
	streams["swing"] = _wav(_mix([_swoosh(0.16, 3200.0, 900.0, 0.5), _hum(0.16, 220.0, 0.25)]))
	streams["swing_heavy"] = _wav(_mix([_swoosh(0.3, 1800.0, 300.0, 0.7), _hum(0.3, 140.0, 0.35)]))
	streams["hit"] = _wav(_mix([_thump(0.14, 160.0, 60.0, 0.8, 0.01), _noise_burst(0.06, 0.5, 5000.0), _metal([1400.0, 2300.0], [0.06, 0.04], 0.1, 0.4)]))
	streams["hit_heavy"] = _wav(_mix([_thump(0.3, 120.0, 40.0, 1.0, 0.02), _noise_burst(0.12, 0.6, 2500.0), _metal([700.0, 1150.0], [0.12, 0.08], 0.2, 0.4)]))
	streams["parry"] = _wav(_mix([_metal([1975.0, 2960.0, 4180.0, 6020.0], [0.5, 0.32, 0.2, 0.12], 0.75, 0.5), _noise_burst(0.02, 0.7, 7000.0), _hum(0.4, 880.0, 0.15)]))
	streams["block"] = _wav(_mix([_metal([900.0, 1400.0, 2100.0], [0.15, 0.1, 0.06], 0.3, 0.45), _thump(0.1, 130.0, 70.0, 0.4, 0.01)]))
	streams["hurt"] = _wav(_mix([_thump(0.22, 100.0, 40.0, 0.9, 0.015), _noise_burst(0.12, 0.4, 1200.0)]))
	streams["break"] = _wav(_mix([_metal([220.0, 330.0, 470.0, 700.0, 1310.0], [1.1, 0.8, 0.6, 0.45, 0.3], 1.3, 0.42), _thump(0.4, 90.0, 30.0, 0.8, 0.02)]))
	streams["execute"] = _wav(_mix([_thump(0.45, 130.0, 30.0, 1.0, 0.03), _swoosh(0.3, 4000.0, 500.0, 0.5), _chime([987.8, 1318.5, 1975.5], 0.06, 0.22)]))
	streams["warn"] = _wav(_metal([1760.0, 2637.0, 3520.0], [0.45, 0.28, 0.18], 0.55, 0.4))
	streams["jump"] = _wav(_mix([_swoosh(0.12, 900.0, 1800.0, 0.35), _thump(0.08, 180.0, 90.0, 0.3, 0.005)]))
	streams["walljump"] = _wav(_mix([_swoosh(0.18, 1200.0, 2600.0, 0.45), _metal([1200.0, 1800.0], [0.08, 0.05], 0.15, 0.3)]))
	streams["dash"] = _wav(_mix([_swoosh(0.22, 4000.0, 600.0, 0.6), _hum(0.22, 330.0, 0.2)]))
	streams["land"] = _wav(_mix([_thump(0.14, 120.0, 55.0, 0.6, 0.01), _noise_burst(0.05, 0.25, 1500.0)]))
	streams["step"] = _wav(_mix([_noise_burst(0.04, 0.25, 3000.0), _metal([2400.0], [0.02], 0.05, 0.2)]))
	streams["dive"] = _wav(_mix([_thump(0.7, 80.0, 25.0, 1.0, 0.04), _noise_burst(0.5, 0.7, 900.0), _swell(0.6, 45.0, 0.4)]))
	streams["dive_start"] = _wav(_swoosh(0.4, 600.0, 3500.0, 0.55))
	streams["zip"] = _wav(_mix([_swoosh(0.18, 5000.0, 1500.0, 0.55), _hum(0.18, 440.0, 0.25)]))
	streams["bolt"] = _wav(_mix([_swoosh(0.2, 2500.0, 800.0, 0.35), _hum(0.2, 520.0, 0.2)]))
	streams["enemy_swing"] = _wav(_swoosh(0.2, 2000.0, 600.0, 0.4))
	streams["leap"] = _wav(_swoosh(0.3, 800.0, 2400.0, 0.4))
	streams["die"] = _wav(_mix([_noise_burst(0.25, 0.5, 2500.0), _metal([300.0, 450.0], [0.2, 0.15], 0.3, 0.3)]))
	streams["wave"] = _wav(_mix([_metal([130.8, 196.0, 261.6], [1.6, 1.3, 1.0], 1.8, 0.35), _thump(0.6, 60.0, 30.0, 0.8, 0.02)]))
	streams["upgrade"] = _wav(_chime([523.3, 659.3, 784.0, 1046.5, 1318.5], 0.05, 0.3))
	streams["victory"] = _wav(_mix([_metal([261.6, 392.0, 523.3, 784.0], [2.4, 2.0, 1.6, 1.2], 2.6, 0.3), _chime([523.3, 659.3, 784.0, 1046.5, 1318.5], 0.18, 0.25)]))
	streams["death"] = _wav(_mix([_swell(2.0, 41.0, 0.7), _metal([110.0, 164.8, 220.0], [2.0, 1.5, 1.2], 2.0, 0.25)]))
	streams["wind"] = _wav(_wind(4.0), true)
	streams["friction"] = _wav(_friction(1.0), true)
	streams["hum"] = _wav(_city_hum(6.0), true)
	streams["beat"] = _wav(_beat(), true)


func _hum(dur: float, f: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var u := float(i) / n
		out[i] = (sin(TAU * f * t) + 0.5 * sin(TAU * f * 2.0 * t) + 0.25 * sin(TAU * f * 3.01 * t)) * amp * sin(PI * u) * 0.6
	return out


func _friction(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	for i in n:
		var t := float(i) / RATE
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.35
		out[i] = low * 0.35 * (0.8 + 0.2 * sin(TAU * 13.0 * t)) + sin(TAU * 1100.0 * t) * 0.02
	var fade := int(0.1 * RATE)
	for i in fade:
		var w := float(i) / fade
		out[i] = out[i] * w + out[n - fade + i] * (1.0 - w)
	return out


func _city_hum(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	for i in n:
		var t := float(i) / RATE
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.01
		out[i] = sin(TAU * 55.0 * t) * 0.08 + sin(TAU * 110.0 * t) * 0.04 + low * 1.2
	var fade := int(0.4 * RATE)
	for i in fade:
		var w := float(i) / fade
		out[i] = out[i] * w + out[n - fade + i] * (1.0 - w)
	return out


# Four bars at 128 bpm: kick, off-beat hats, a sub bass and an in-scale pentatonic arpeggio.
func _beat() -> PackedFloat32Array:
	var beat := 60.0 / 128.0
	var bars := 4
	var n := int(beat * 4.0 * bars * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var kick := _thump(0.35, 140.0, 42.0, 0.9, 0.006)
	var hat := _noise_burst(0.05, 0.18, 9000.0)
	var steps := bars * 16
	var roots := [55.0, 55.0, 49.0, 58.27]
	var scale := [1.0, 1.1892, 1.3348, 1.4983, 1.7818, 2.0]   # in-sen flavoured
	for s in steps:
		var start := int(s * beat / 4.0 * RATE)
		if s % 4 == 0:
			_add(out, kick, start)
		if s % 4 == 2:
			_add(out, hat, start)
		var root: float = roots[(s / 16) % 4]
		if s % 2 == 0:
			_add(out, _tone(beat / 2.0, root, 0.22, 0.9), start)
		if s % 3 == 0 or s % 8 == 5:
			var note: float = root * 8.0 * float(scale[(s * 3 + s / 8) % scale.size()])
			_add(out, _tone(beat / 3.0, note, 0.06, 0.4), start)
	return out


func _tone(dur: float, f: float, amp: float, decay: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var u := float(i) / n
		out[i] = (sin(TAU * f * t) + 0.3 * signf(sin(TAU * f * t))) * amp * exp(-u * 4.0 / decay) * minf(u * 40.0, 1.0)
	return out


func _add(out: PackedFloat32Array, part_samples: PackedFloat32Array, start: int) -> void:
	for i in part_samples.size():
		var j := start + i
		if j < out.size():
			out[j] += part_samples[i]


# ---------------- building blocks ----------------
func _env(t: float, dur: float, attack: float) -> float:
	if t < attack:
		return t / attack
	return pow(1.0 - (t - attack) / maxf(dur - attack, 0.0001), 2.0)


func _swoosh(dur: float, f0: float, f1: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var band := 0.0
	for i in n:
		var t := float(i) / n
		var fc := lerpf(f0, f1, t)
		var f := 2.0 * sin(PI * fc / RATE)
		var x := rng.randf_range(-1.0, 1.0)
		low += f * band
		var high := x - low - 0.6 * band
		band += f * high
		out[i] = band * amp * _env(t, 1.0, 0.25)
	return out


func _thump(dur: float, f0: float, f1: float, amp: float, click: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var u := float(i) / n
		var f := f0 * pow(f1 / f0, u)
		ph += TAU * f / RATE
		var v := sin(ph) * exp(-u * 4.5) * amp
		if t < click:
			v += rng.randf_range(-1.0, 1.0) * (1.0 - t / click) * 0.7
		out[i] = v
	return out


func _noise_burst(dur: float, amp: float, cutoff: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var a := clampf(cutoff / RATE * 6.0, 0.01, 1.0)
	for i in n:
		low += (rng.randf_range(-1.0, 1.0) - low) * a
		out[i] = low * amp * exp(-float(i) / n * 5.0) * 2.0
	return out


func _metal(freqs: Array, decays: Array, dur: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in freqs.size():
			v += sin(TAU * float(freqs[k]) * t) * exp(-t / float(decays[k]))
		out[i] = v * amp / freqs.size() * 2.0
	return out


func _chime(notes: Array, gap: float, amp: float) -> PackedFloat32Array:
	var dur := gap * notes.size() + 1.2
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for k in notes.size():
		var start := int(k * gap * RATE)
		var f: float = notes[k]
		for i in range(start, n):
			var t := float(i - start) / RATE
			out[i] += (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.01 * t)) * exp(-t / 0.45) * amp * 0.5
	return out


func _swell(dur: float, f: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	for i in n:
		var u := float(i) / n
		var t := float(i) / RATE
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.02
		var e := sin(PI * u)
		out[i] = (sin(TAU * f * t) * 0.7 + sin(TAU * f * 1.5 * t) * 0.3 + low * 3.0) * e * amp
	return out


func _roar(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var ph := 0.0
	for i in n:
		var u := float(i) / n
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.08
		var f := 70.0 + 25.0 * sin(u * 9.0)
		ph += TAU * f / RATE
		out[i] = (sin(ph) * 0.5 + signf(sin(ph)) * 0.15 + low * 2.0) * sin(PI * u) * 0.7
	return out


# Higurashi, the evening cicada: bursts of fast pulses that fade, layered at three pitches.
func _cicadas(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var voices := [[4300.0, 9.0, 0.0, 0.10], [3900.0, 7.5, 1.3, 0.07], [5100.0, 11.0, 2.4, 0.05]]
	for v in voices:
		var f: float = v[0]
		var rate: float = v[1]
		var offset: float = v[2]
		var amp: float = v[3]
		for i in n:
			var t := float(i) / RATE
			var tt := fmod(t + offset, dur)
			var phrase := fmod(tt, 2.0) / 2.0               # a 2 s phrase that fades out
			var pulse := pow(maxf(sin(TAU * rate * t), 0.0), 6.0)
			out[i] += sin(TAU * f * t) * pulse * (1.0 - phrase) * amp
	return out


func _wind(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var low2 := 0.0
	for i in n:
		var u := float(i) / n
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.03
		low2 += (low - low2) * 0.05
		var gust := 0.55 + 0.3 * sin(TAU * u) + 0.15 * sin(TAU * u * 3.0)
		out[i] = low2 * 5.0 * gust
	# Cross-fade the ends so the loop is seamless.
	var fade := int(0.4 * RATE)
	for i in fade:
		var w := float(i) / fade
		out[i] = out[i] * w + out[n - fade + i] * (1.0 - w)
	return out


# Two-bar taiko pattern for boss fights.
func _taiko() -> PackedFloat32Array:
	var bar := 2.4
	var n := int(bar * 2.0 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var hits := [[0.0, 1.0], [0.6, 0.55], [0.9, 0.5], [1.2, 0.9], [1.8, 0.6], [2.4, 1.0], [3.0, 0.55], [3.3, 0.5], [3.6, 0.9], [4.05, 0.45], [4.2, 0.6], [4.5, 0.7]]
	for h in hits:
		var drum := _thump(0.5, 95.0, 42.0, float(h[1]) * 0.9, 0.01)
		var start := int(float(h[0]) * RATE)
		for i in drum.size():
			if start + i < n:
				out[start + i] += drum[i]
	return out


func _mix(parts: Array) -> PackedFloat32Array:
	var n := 0
	for p in parts:
		n = maxi(n, p.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for p in parts:
		for i in p.size():
			out[i] += p[i]
	return out


func _wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w
