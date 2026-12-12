class_name Sfx
extends Node
## All sounds are synthesized at runtime (no audio files): effects are made on
## first use and cached; music is two short looping tracks built from a chord
## progression. Effects go to the "SFX" bus, music to "Music" (see game.gd).

const RATE := 22050

var _cache := {}
var _music: AudioStreamPlayer
var _music_track := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.volume_db = -6.0
	add_child(_music)


# ---------------------------------------------------------------- effects

const DURATIONS := {
	"shot": 0.35, "boom": 1.6, "beep": 0.06, "oof": 0.32, "die": 1.0, "boing": 0.4,
	"bonk": 0.25, "whee": 0.45, "aah": 0.9, "click": 0.05, "pop": 0.08, "break": 0.5,
	"win": 1.3, "fail": 1.1, "star": 0.35, "unlock": 0.7, "spring": 0.35, "thud": 0.25,
}


func get_sound(kind: String) -> AudioStreamWAV:
	if _cache.has(kind):
		return _cache[kind]
	var dur: float = DURATIONS.get(kind, 0.4)
	var n := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var phase2 := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		match kind:
			"shot":
				lp += ((randf() * 2.0 - 1.0) - lp) * 0.5
				s = lp * exp(-t * 22.0) * 1.1 + sin(t * TAU * 85.0) * exp(-t * 18.0) * 0.7
				s += (randf() * 2.0 - 1.0) * exp(-t * 60.0) * 0.6
			"boom":
				lp += ((randf() * 2.0 - 1.0) - lp) * 0.08
				s = lp * 3.0 * exp(-t * 3.5) + sin(t * TAU * (55.0 - t * 20.0)) * exp(-t * 4.0) * 0.8
				if t < 0.02:
					s += (randf() * 2.0 - 1.0) * 0.8
			"beep":
				s = sin(t * TAU * 1900.0) * 0.5
			"oof":
				phase += (200.0 - 90.0 * t / dur) / RATE
				var saw := fmod(phase, 1.0) * 2.0 - 1.0
				lp += (saw - lp) * 0.18
				s = lp * minf(t * 60.0, 1.0) * exp(-t * 7.0) * 1.6
			"die":
				phase += TAU * (420.0 * exp(-t * 2.2) + 60.0) * (1.0 + sin(t * TAU * 7.0) * 0.03) / RATE
				s = (sin(phase) * 0.6 + sin(phase * 2.0) * 0.2) * minf(t * 30.0, 1.0) * (1.0 - t / dur)
			"bonk":
				phase += TAU * (900.0 * exp(-t * 18.0) + 300.0) / RATE
				s = sin(phase) * exp(-t * 14.0) * 0.8
			"whee":
				# Rising then falling squeaky voice.
				var f := 500.0 + 500.0 * sin(t / dur * PI)
				phase += f / RATE
				var sq := fmod(phase, 1.0) * 2.0 - 1.0
				lp += (sq - lp) * 0.3
				s = lp * sin(t / dur * PI) * 0.7
			"aah":
				# Panicked wobbling scream.
				var f := 380.0 + sin(t * TAU * 9.0) * 40.0 - t * 60.0
				phase += f / RATE
				var saw := fmod(phase, 1.0) * 2.0 - 1.0
				lp += (saw - lp) * 0.25
				s = lp * minf(t * 20.0, 1.0) * (1.0 - t / dur) * 0.9
			"click":
				s = (randf() * 2.0 - 1.0) * exp(-t * 300.0) * 0.6
			"pop":
				phase += TAU * (600.0 + 900.0 * t / dur) / RATE
				s = sin(phase) * exp(-t * 30.0) * 0.5
			"break":
				# Glassy shards: noise bursts plus high ringing.
				s = (randf() * 2.0 - 1.0) * exp(-t * 9.0) * 0.6
				s += sin(t * TAU * 3100.0) * exp(-t * 12.0) * 0.25 + sin(t * TAU * 4700.0) * exp(-t * 16.0) * 0.2
			"spring":
				phase += TAU * (180.0 + 520.0 * t / dur) / RATE
				s = sin(phase) * exp(-t * 6.0) * 0.6 * (1.0 + sin(t * TAU * 30.0) * 0.3)
			"thud":
				phase += TAU * (90.0 - 40.0 * t / dur) / RATE
				lp += ((randf() * 2.0 - 1.0) - lp) * 0.05
				s = (sin(phase) * 0.8 + lp * 1.5) * exp(-t * 18.0)
			"star":
				phase += TAU * 1320.0 / RATE
				phase2 += TAU * 1980.0 / RATE
				s = (sin(phase) + sin(phase2) * 0.5) * exp(-t * 9.0) * 0.4
			"win", "fail", "unlock":
				s = _jingle(kind, t)
			_:
				# "boing": a springy drop.
				phase += TAU * (260.0 + 520.0 * exp(-t * 9.0)) / RATE
				s = sin(phase) * exp(-t * 6.0) * 0.7
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	_cache[kind] = wav
	return wav


## Short note sequences: [time, midi note, length].
func _jingle(kind: String, t: float) -> float:
	var notes: Array
	match kind:
		"win":
			notes = [[0.0, 72, 0.15], [0.15, 76, 0.15], [0.3, 79, 0.15], [0.45, 84, 0.8]]
		"fail":
			notes = [[0.0, 67, 0.25], [0.25, 63, 0.25], [0.5, 60, 0.6]]
		_:
			notes = [[0.0, 79, 0.12], [0.1, 84, 0.12], [0.2, 88, 0.12], [0.3, 91, 0.4]]
	var s := 0.0
	for nt in notes:
		var local: float = t - nt[0]
		if local >= 0.0 and local < nt[2] + 0.3:
			var f := 440.0 * pow(2.0, (nt[1] - 69) / 12.0)
			var env := minf(local * 80.0, 1.0) * exp(-local * 4.0)
			s += (sin(local * TAU * f) + 0.3 * sin(local * TAU * f * 2.0)) * env * 0.35
	return s


# ---------------------------------------------------------------- music

## track: "title" (relaxed) or "play" (upbeat). Built once, then looped.
func play_music(track: String) -> void:
	if _music_track == track and _music.playing:
		return
	_music_track = track
	var key := "music_" + track
	if not _cache.has(key):
		_cache[key] = _make_music(track == "play")
	_music.stream = _cache[key]
	_music.play()


func stop_music() -> void:
	_music.stop()
	_music_track = ""


func _make_music(upbeat: bool) -> AudioStreamWAV:
	var rate := 16000
	var bpm := 124.0 if upbeat else 92.0
	var beat := 60.0 / bpm
	# Am - F - C - G, two bars each... one bar each, played twice.
	var chords := [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]]
	var bars := 8
	var total := beat * 4.0 * bars
	var n := int(total * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var f := func(m: int) -> float: return 440.0 * pow(2.0, (m - 69) / 12.0)
	for bar in bars:
		var ch: Array = chords[bar % 4]
		var bar_t := bar * beat * 4.0
		# Pad: soft chord for the whole bar.
		_add_tone(buf, rate, bar_t, beat * 4.0, [f.call(ch[0]), f.call(ch[1]), f.call(ch[2])], 0.06, 0.4, 1.5, "sine")
		for b in 4:
			var bt := bar_t + b * beat
			# Bass on every beat (root, octave down).
			_add_tone(buf, rate, bt, beat * 0.9, [f.call(ch[0] - 12)], 0.22, 0.01, 6.0 if upbeat else 4.0, "tri")
			# Kick on 1 and 3 (every beat when upbeat).
			if upbeat or b % 2 == 0:
				_add_kick(buf, rate, bt)
			# Arpeggio: eighth notes cycling through the chord, an octave up.
			for e in 2:
				var note: int = ch[(b * 2 + e) % 3] + 12
				if not upbeat and e == 1:
					continue
				_add_tone(buf, rate, bt + e * beat * 0.5, beat * 0.45, [f.call(note)], 0.09, 0.005, 9.0, "pluck")
			if upbeat:
				_add_hat(buf, rate, bt + beat * 0.5)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


func _add_tone(buf: PackedFloat32Array, rate: int, start: float, length: float, freqs: Array,
		amp: float, attack: float, decay: float, shape: String) -> void:
	var i0 := int(start * rate)
	var count := int(length * rate)
	for i in count:
		var idx := i0 + i
		if idx >= buf.size():
			break
		var t := float(i) / rate
		var env := minf(t / maxf(attack, 0.001), 1.0) * exp(-t * decay)
		var tail := minf((length - t) * 30.0, 1.0)
		var s := 0.0
		for fr in freqs:
			var ph: float = fmod(t * fr, 1.0)
			match shape:
				"tri":
					s += 1.0 - 4.0 * absf(ph - 0.5)
				"pluck":
					s += sin(ph * TAU) + 0.4 * sin(ph * TAU * 2.0) * exp(-t * 20.0)
				_:
					s += sin(ph * TAU) + 0.2 * sin(ph * TAU * 2.0)
		buf[idx] += s * amp * env * tail


func _add_kick(buf: PackedFloat32Array, rate: int, start: float) -> void:
	var i0 := int(start * rate)
	var ph := 0.0
	for i in int(0.25 * rate):
		var idx := i0 + i
		if idx >= buf.size():
			break
		var t := float(i) / rate
		ph += TAU * (45.0 + 90.0 * exp(-t * 30.0)) / rate
		buf[idx] += sin(ph) * exp(-t * 12.0) * 0.45


func _add_hat(buf: PackedFloat32Array, rate: int, start: float) -> void:
	var i0 := int(start * rate)
	var prev := 0.0
	for i in int(0.05 * rate):
		var idx := i0 + i
		if idx >= buf.size():
			break
		var t := float(i) / rate
		var w := randf() * 2.0 - 1.0
		buf[idx] += (w - prev) * exp(-t * 80.0) * 0.08   # high-passed noise
		prev = w
