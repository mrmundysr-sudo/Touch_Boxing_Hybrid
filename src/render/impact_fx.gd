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
