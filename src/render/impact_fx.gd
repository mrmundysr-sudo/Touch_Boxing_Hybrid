class_name ImpactFX
extends Node2D
## Brief hand-drawn effects: impact stars + speed lines, block rings, dust scribbles, dodge swooshes,
## floating call-outs ("COUNTER!"), and dizzy stars. Entries are tiny dictionaries; drawing is immediate.

var _fx: Array = []
var _dizzy: Array = []       # [{pos: Vector2, t: float}] set every frame by the presenter
var _t: float = 0.0

func clear() -> void:
	_fx.clear()
	_dizzy.clear()

func impact(pos: Vector2, power: float, dir: float) -> void:
	_fx.append({"k": "impact", "p": pos, "t": 0.0, "d": 0.22 + 0.06 * power, "s": 0.7 + 0.5 * power, "dir": dir, "seed": randf() * 50.0})
	if GameSettings.illustrated():
		# spray: blood (full) or sweat (reduced) flicks off in the punch direction on solid hits
		if power > 0.9:
			var blood := GameSettings.blood_full and power > 1.3
			_fx.append({"k": "spray", "p": pos + Vector2(dir * 20.0, 10.0), "t": 0.0, "d": 0.45, "s": 0.45 + 0.2 * power, "dir": dir, "seed": randf() * 50.0, "tex": ("blood_0" if randf() < 0.5 else "blood_1") if blood else "sweat_splash"})
		for i in int(3 + power * 3.0):
			_fx.append({"k": "spark", "p": pos, "t": 0.0, "d": 0.25 + randf() * 0.15, "s": 1.0, "dir": dir, "seed": randf() * 50.0,
				"v": Vector2(dir * randf_range(120.0, 420.0), randf_range(-320.0, 160.0))})

func block(pos: Vector2) -> void:
	_fx.append({"k": "block", "p": pos, "t": 0.0, "d": 0.25, "s": 1.0, "seed": randf() * 50.0})

func dust(pos: Vector2, size: float = 1.0) -> void:
	_fx.append({"k": "dust", "p": pos, "t": 0.0, "d": 0.9, "s": size, "seed": randf() * 50.0})

func swoosh(pos: Vector2, dir: float) -> void:
	_fx.append({"k": "swoosh", "p": pos, "t": 0.0, "d": 0.3, "s": 1.0, "dir": dir, "seed": randf() * 50.0})

func callout(text: String, pos: Vector2, col: Color = Color(0.72, 0.12, 0.1)) -> void:
	_fx.append({"k": "text", "p": pos, "t": 0.0, "d": 0.9, "s": 1.0, "text": text, "col": col, "seed": randf() * 50.0})

func set_dizzy(list: Array) -> void:
	_dizzy = list

func _process(dt: float) -> void:
	_t += dt
	for f in _fx:
		f.t += dt
	_fx = _fx.filter(func(f): return f.t < f.d)
	queue_redraw()

func _draw() -> void:
	if GameSettings.illustrated():
		_draw_ill()
		return
	for f in _fx:
		var u: float = f.t / f.d
		match f.k:
			"impact": _draw_impact(f, u)
			"block": _draw_block(f, u)
			"dust": _draw_dust(f, u)
			"swoosh": _draw_swoosh(f, u)
			"text": _draw_text(f, u)
	for d in _dizzy:
		_draw_dizzy(d.pos, d.t)

func _draw_impact(f: Dictionary, u: float) -> void:
	var p: Vector2 = f.p
	var sz: float = 70.0 * f.s * (0.5 + 0.7 * Animator_ease(u))
	var a := 1.0 - u * u
	# jagged star (paper-white fill with graphite outline)
	var pts := PackedVector2Array()
	var n := 12
	for i in n * 2:
		var ang: float = TAU * float(i) / float(n * 2) + f.seed
		var r: float = sz * (1.0 if i % 2 == 0 else 0.5) * (0.85 + 0.3 * Pencil.hash01(f.seed + float(i)))
		pts.append(p + Vector2(cos(ang), sin(ang)) * r)
	draw_colored_polygon(pts, Color(1.0, 0.97, 0.86, 0.92 * a))
	var line := pts.duplicate()
	line.append(pts[0])
	draw_polyline(line, Color(0.1, 0.1, 0.12, a), 3.0, true)
	var inner := PackedVector2Array()
	for i in n:
		var ang: float = TAU * float(i) / float(n) + f.seed * 2.0
		inner.append(p + Vector2(cos(ang), sin(ang)) * sz * 0.38)
	inner.append(inner[0])
	draw_polyline(inner, Color(0.72, 0.16, 0.14, 0.8 * a), 2.2, true)
	# speed lines
	for i in 14:
		var ang: float = TAU * float(i) / 14.0 + f.seed
		var r0 := sz * (1.05 + 0.15 * Pencil.hash01(f.seed + float(i) * 2.0))
		var r1 := r0 + sz * (0.45 + 0.4 * Pencil.hash01(f.seed + float(i) * 5.0)) * (0.3 + u)
		draw_line(p + Vector2(cos(ang), sin(ang)) * r0, p + Vector2(cos(ang), sin(ang)) * r1, Color(0.1, 0.1, 0.12, a * 0.9), 2.6, true)

static func Animator_ease(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)

func _draw_block(f: Dictionary, u: float) -> void:
	var p: Vector2 = f.p
	var a := 1.0 - u
	for i in 2:
		var r: float = 22.0 + 60.0 * Animator_ease(u) + 14.0 * float(i)
		draw_arc(p, r, 0.0, TAU, 28, Color(0.1, 0.1, 0.12, a * (0.9 - 0.4 * float(i))), 3.0 - float(i), true)
	for i in 6:
		var ang: float = TAU * float(i) / 6.0 + f.seed
		draw_line(p + Vector2(cos(ang), sin(ang)) * 30.0, p + Vector2(cos(ang), sin(ang)) * (50.0 + 30.0 * u), Color(0.1, 0.1, 0.12, a), 2.4, true)

func _draw_dust(f: Dictionary, u: float) -> void:
	var p: Vector2 = f.p
	var a := (1.0 - u) * 0.8
	for i in 9:
		var ang: float = PI + PI * float(i) / 8.0
		var r: float = (40.0 + 90.0 * Animator_ease(u)) * f.s * (0.7 + 0.5 * Pencil.hash01(f.seed + float(i)))
		var c := p + Vector2(cos(ang) * r * 1.6, sin(ang) * r * 0.45 - 20.0 * u)
		draw_arc(c, 26.0 * f.s * (0.6 + u), 0.0, TAU, 14, Color(0.15, 0.15, 0.17, a), 2.6, true)
		draw_arc(c + Vector2(4, 3), 17.0 * f.s * (0.6 + u), 0.0, TAU, 12, Color(0.15, 0.15, 0.17, a * 0.6), 1.8, true)

func _draw_swoosh(f: Dictionary, u: float) -> void:
	var p: Vector2 = f.p
	var a := (1.0 - u) * 0.8
	var d: float = f.dir
	for i in 3:
		var y := float(i) * 16.0 - 16.0
		var pts := PackedVector2Array([p + Vector2(-d * 20.0 * float(i), y), p + Vector2(-d * (70.0 + 30.0 * u), y + 6.0 * sin(float(i))), p + Vector2(-d * (130.0 + 60.0 * u), y)])
		draw_polyline(Pencil.smooth(pts, 4, false), Color(0.1, 0.1, 0.12, a), 2.6 - float(i) * 0.5, true)

func _draw_text(f: Dictionary, u: float) -> void:
	var font := ThemeDB.fallback_font
	var p: Vector2 = f.p + Vector2(0, -50.0 * Animator_ease(u))
	var a := 1.0 - maxf(0.0, (u - 0.6) / 0.4)
	var sz := int(44.0 * (0.6 + 0.6 * Animator_ease(minf(u * 3.0, 1.0))))
	draw_set_transform(p, -0.08, Vector2.ONE)
	var col: Color = f.col
	draw_string_outline(font, Vector2(-120, 0), f.text, HORIZONTAL_ALIGNMENT_CENTER, 240.0, sz, 10, Color(0.97, 0.94, 0.86, a))
	draw_string(font, Vector2(-120, 0), f.text, HORIZONTAL_ALIGNMENT_CENTER, 240.0, sz, Color(col.r, col.g, col.b, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_dizzy(pos: Vector2, t: float) -> void:
	for i in 3:
		var a := t * 5.0 + TAU * float(i) / 3.0
		var c := pos + Vector2(cos(a) * 90.0, sin(a) * 22.0 - 98.0)
		var star := PackedVector2Array()
		for k in 10:
			var ang: float = TAU * float(k) / 10.0 - PI * 0.5
			var r: float = 15.0 if k % 2 == 0 else 6.5
			star.append(c + Vector2(cos(ang), sin(ang)) * r)
		draw_colored_polygon(star, Color(1.0, 0.95, 0.7, 0.95))
		star.append(star[0])
		draw_polyline(star, Color(0.1, 0.1, 0.12), 2.2, true)

# ------------------------------------------------------------------ illustrated skin (effects-sheet art)

func _tex(n: String) -> Texture2D:
	return HybridAssets.fx_tex(n)

func _sprite(n: String, p: Vector2, rot: float, scl: float, a: float, flip: bool = false) -> void:
	var t := _tex(n)
	if t == null:
		return
	draw_set_transform(p, rot, Vector2(-scl if flip else scl, scl))
	draw_texture(t, -Vector2(t.get_width(), t.get_height()) * 0.5, Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_ill() -> void:
	for f in _fx:
		var u: float = f.t / f.d
		var e := Animator_ease(u)
		match f.k:
			"impact":
				var big: float = f.s
				var n := "impact_yellow" if big < 1.1 else ("impact_orange" if big < 1.6 else "impact_red")
				_sprite(n, f.p, f.seed, (0.45 + 0.55 * e) * (0.55 + 0.35 * big), (1.0 - u * u))
				_sprite("spark_orange", f.p, -f.seed, (0.3 + 0.9 * e) * 0.6, (1.0 - u) * 0.7)
			"spark":
				var v: Vector2 = f.v
				var p: Vector2 = f.p + v * f.t + Vector2(0, 600.0) * f.t * f.t
				var tail := p - v.normalized() * (18.0 + 30.0 * (1.0 - u))
				draw_line(tail, p, Color(1.0, 0.9, 0.55, 1.0 - u), 3.0, true)
				draw_circle(p, 2.2, Color(1, 1, 0.9, 1.0 - u))
			"spray":
				var dirv := Vector2(f.dir, -0.2).normalized()
				_sprite(f.tex, f.p + dirv * 60.0 * e, f.seed * 0.1, f.s * (0.6 + 0.6 * e), (1.0 - u) * 0.9, f.dir < 0.0)
			"block":
				_sprite("spark_blue", f.p, f.seed, 0.35 + 0.55 * e, 1.0 - u)
				_sprite("impact_dust", f.p, f.seed * 2.0, 0.25 + 0.35 * e, (1.0 - u) * 0.6)
			"dust":
				var sz: float = f.s
				_sprite("ground_burst", f.p + Vector2(0, 20), 0.0, (0.7 + 0.6 * e) * sz, (1.0 - u) * 0.9)
				_sprite("dust_cloud", f.p + Vector2(-110 * e * sz, -10), 0.0, (0.5 + 0.4 * e) * sz, (1.0 - u) * 0.8)
				_sprite("dust_low", f.p + Vector2(120 * e * sz, 0), 0.0, (0.5 + 0.4 * e) * sz, (1.0 - u) * 0.8)
			"swoosh":
				_sprite("trail_white", f.p + Vector2(-f.dir * 50.0 * e, 0), 0.0, 0.55, (1.0 - u) * 0.85, f.dir > 0.0)
			"text":
				_draw_text_ill(f, u)
	for d in _dizzy:
		var frame := int(d.t * 8.0) % 4
		_sprite("dizzy_%d" % frame, d.pos + Vector2(0, -150), sin(d.t * 2.0) * 0.1, 0.62, 0.95)

func _draw_text_ill(f: Dictionary, u: float) -> void:
	var p: Vector2 = f.p + Vector2(0, -40.0 * Animator_ease(u))
	var a := 1.0 - maxf(0.0, (u - 0.6) / 0.4)
	var pop := 0.6 + 0.6 * Animator_ease(minf(u * 3.0, 1.0))
	if f.text == "COUNTER!":
		_sprite("txt_counter", p, -0.06, pop * 0.9, a)
		return
	if f.text == "POW!!":
		_sprite("txt_combo", p, -0.06, pop * 0.9, a)
		return
	draw_set_transform(p, -0.08, Vector2(pop, pop))
	var col: Color = f.col
	HudArt.text(self, f.text, Vector2(-150, 0), 54, Color(col.r * 0.6 + 0.4, col.g * 0.6 + 0.4, col.b * 0.6 + 0.4, a), HudArt.display(), Color(0.08, 0.05, 0.03, a), 10, HORIZONTAL_ALIGNMENT_CENTER, 300.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
