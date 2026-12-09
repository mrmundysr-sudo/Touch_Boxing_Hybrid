class_name AudioManager
extends Node
## Procedural audio (no sample files). Follows "Touch Smart Audio" principles:
##  * Non-intrusive: short, quiet-by-default SFX, no music track, nothing loud on start-up.
##  * Independent volumes: separate SFX and CROWD buses (settings are persisted).
##  * Plays nicely with the user's own music: we never request exclusive audio focus and ship no music,
##    so background music from other apps keeps playing underneath (Godot's Android/iOS drivers mix by default).
## All sounds are synthesised at start-up into 22.05 kHz 16-bit AudioStreamWAV (~0.4 MB RAM total).

const RATE := 22050
var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _crowd_player: AudioStreamPlayer
var _cheer_player: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()
var _next: int = 0

func _ready() -> void:
	_rng.seed = 4242
	_setup_buses()
	_synthesize_all()
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_crowd_player = AudioStreamPlayer.new()
	_crowd_player.bus = "Crowd"
	_crowd_player.stream = _streams["crowd_loop"]
	add_child(_crowd_player)
	_cheer_player = AudioStreamPlayer.new()
	_cheer_player.bus = "Crowd"
	add_child(_cheer_player)
	apply_settings()

func _setup_buses() -> void:
	for n in ["SFX", "Crowd"]:
		if AudioServer.get_bus_index(n) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(idx, n)
			AudioServer.set_bus_send(idx, "Master")

func apply_settings() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(GameSettings.sfx, 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Crowd"), linear_to_db(maxf(GameSettings.crowd, 0.0001)))

func start_ambience() -> void:
	if not _crowd_player.playing:
		_crowd_player.volume_db = -14.0
		_crowd_player.play()

func stop_ambience() -> void:
	_crowd_player.stop()

## Swell the crowd (0..1) briefly on exciting moments.
func crowd_react(kind: String, strength: float = 1.0) -> void:
	var key := "cheer" if kind == "cheer" else ("ooh" if kind == "ooh" else "roar")
	_cheer_player.stream = _streams[key]
	_cheer_player.volume_db = linear_to_db(clampf(strength, 0.1, 1.0)) - 4.0
	_cheer_player.pitch_scale = _rng.randf_range(0.95, 1.05)
	_cheer_player.play()

func play(name: String, vol: float = 1.0, pitch: float = 1.0, jitter: float = 0.06) -> void:
	if not _streams.has(name) or _pool.is_empty():
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _streams[name]
	p.volume_db = linear_to_db(clampf(vol, 0.01, 1.5))
	p.pitch_scale = pitch * (1.0 + _rng.randf_range(-jitter, jitter))
	p.play()

# ------------------------------------------------------------------ synthesis

func _wav(data: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		var v := int(clampf(data[i], -1.0, 1.0) * 32000.0)
		bytes.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = data.size()
	return w

func _thud(f0: float, f1: float, decay: float, noise: float, dur: float, drive: float = 1.0) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := f1 + (f0 - f1) * exp(-t * 26.0)
		ph += TAU * f / RATE
		var tone := sin(ph) * exp(-t * decay)
		lp += 0.25 * ((_rng.randf() * 2.0 - 1.0) - lp)
		var nz := lp * exp(-t * 55.0) * noise
		var click := exp(-t * 400.0) * 0.5
		out[i] = tanh((tone + nz + click) * drive) * 0.9
	return out

func _whoosh(dur: float, lo: float, hi: float, level: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var l1 := 0.0
	var l2 := 0.0
	for i in n:
		var t := float(i) / float(n)
		var env := sin(t * PI)
		env *= env
		var cut := lerpf(lo, hi, t)
		var a := clampf(cut / float(RATE) * 6.0, 0.01, 0.9)
		var x := _rng.randf() * 2.0 - 1.0
		l1 += a * (x - l1)
		l2 += a * 0.3 * (l1 - l2)
		out[i] = (l1 - l2) * env * level * 2.0
	return out

func _bell(freq: float, dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var partials := [[1.0, 1.0, 2.2], [2.76, 0.6, 3.0], [5.4, 0.35, 4.5], [8.93, 0.18, 6.0]]
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for p in partials:
			v += sin(TAU * freq * p[0] * t) * p[1] * exp(-t * p[2])
		out[i] = v * 0.35
	return out

func _crowd(dur: float, amp: float, tone: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var l1 := 0.0
	var l2 := 0.0
	var l3 := 0.0
	for i in n:
		var t := float(i) / RATE
		var x := _rng.randf() * 2.0 - 1.0
		l1 += tone * (x - l1)
		l2 += tone * 0.4 * (l1 - l2)
		l3 += 0.004 * (x - l3)
		var swell := 0.65 + 0.35 * sin(t * 1.7) * sin(t * 0.9 + 1.0)
		out[i] = (l2 * 1.8 + l3 * 5.0) * swell * amp
	# seamless-ish loop: crossfade the tail into the head
	var fade := int(0.35 * RATE)
	for i in fade:
		var k := float(i) / float(fade)
		out[i] = out[i] * k + out[n - fade + i] * (1.0 - k)
	return out.slice(0, n - fade)

func _swell(dur: float, attack: float, pitch_mod: float, tone: float, level: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var l1 := 0.0
	var l2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / attack, 1.0) * exp(-maxf(t - attack, 0.0) * (3.2 / dur) * 1.6)
		var x := _rng.randf() * 2.0 - 1.0
		var a := tone * (1.0 + pitch_mod * sin(t * 6.0))
		l1 += a * (x - l1)
		l2 += a * 0.5 * (l1 - l2)
		out[i] = (l1 - l2) * env * level * (0.8 + 0.2 * sin(t * 40.0))
	return out

func _blip(freqs: Array, each: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for f in freqs:
		var n := int(each * RATE)
		for i in n:
			var t := float(i) / RATE
			out.append(sin(TAU * float(f) * t) * exp(-t * 9.0) * 0.4)
	return out

func _synthesize_all() -> void:
	_streams["hit_jab"] = _wav(_thud(170.0, 70.0, 22.0, 0.9, 0.22, 1.4))
	_streams["hit_hook"] = _wav(_thud(130.0, 52.0, 16.0, 0.8, 0.32, 1.6))
	_streams["hit_upper"] = _wav(_thud(115.0, 46.0, 14.0, 0.8, 0.36, 1.8))
	_streams["hit_heavy"] = _wav(_thud(85.0, 34.0, 8.0, 0.9, 0.7, 2.6))
	_streams["hit_counter"] = _wav(_thud(210.0, 60.0, 14.0, 1.2, 0.34, 2.0))
	_streams["block"] = _wav(_thud(240.0, 120.0, 40.0, 1.3, 0.1, 1.1))
	_streams["whoosh"] = _wav(_whoosh(0.16, 900.0, 3800.0, 0.45))
	_streams["whoosh_heavy"] = _wav(_whoosh(0.34, 400.0, 2600.0, 0.6))
	_streams["dodge"] = _wav(_whoosh(0.2, 1500.0, 5000.0, 0.3))
	_streams["bell"] = _wav(_bell(980.0, 1.6))
	_streams["tick"] = _wav(_thud(120.0, 100.0, 30.0, 0.2, 0.12, 1.0))
	_streams["knockdown"] = _wav(_thud(70.0, 28.0, 6.0, 1.0, 0.9, 2.4))
	_streams["special_ready"] = _wav(_blip([660.0, 990.0, 1320.0], 0.07))
	_streams["gasp"] = _wav(_swell(0.5, 0.08, 0.1, 0.14, 0.5))
	_streams["crowd_loop"] = _wav(_crowd(5.0, 0.5, 0.09), true)
	_streams["cheer"] = _wav(_swell(1.6, 0.3, 0.08, 0.2, 0.9))
	_streams["roar"] = _wav(_swell(2.6, 0.45, 0.1, 0.22, 1.1))
	_streams["ooh"] = _wav(_swell(1.1, 0.15, 0.2, 0.11, 0.8))
