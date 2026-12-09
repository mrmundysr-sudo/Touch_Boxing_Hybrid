class_name TouchControls
extends ActionSource
## Touch input module: two on-screen gloves + gesture recognition. Emits GameActions ONLY.
## It owns its own visuals (the glove buttons) and has no references to combat, animation or UI,
## so deleting this node (and its two sibling files) leaves the boxing game untouched.
## Hints it understands via set_hint(): {"enabled": bool, "special_ready": bool, "show_help": bool}

var recognizer := GestureRecognizer.new()
var _hint_special := false
var _show_help := true
var _pressed := {-1: 0.0, 1: 0.0}
var _t: float = 0.0
var _canvas: _Canvas

class _Canvas extends Control:
	var owner_tc: TouchControls
	func _ready() -> void:
		material = Pencil.material()
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
	func _draw() -> void:
		owner_tc._paint(self)

func _ready() -> void:
	_canvas = _Canvas.new()
	_canvas.owner_tc = self
	add_child(_canvas)
	recognizer.action.connect(func(a): game_action.emit(a))

func set_hint(h: Dictionary) -> void:
	if h.has("enabled"):
		if recognizer.enabled and not h.enabled:
			recognizer.reset()
		recognizer.enabled = h.enabled
	if h.has("special_ready"):
		_hint_special = h.special_ready
	if h.has("show_help"):
		_show_help = h.show_help

func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	recognizer.left_center = Vector2(150.0, vs.y - 150.0)
	recognizer.right_center = Vector2(vs.x - 150.0, vs.y - 150.0)
	recognizer.button_radius = 128.0

func _process(dt: float) -> void:
	_t += dt
	_layout()
	recognizer.tick(Time.get_ticks_msec() / 1000.0)
	for g in [-1, 1]:
		var target := 1.0 if recognizer.is_down(g) else 0.0
		_pressed[g] = lerpf(_pressed[g], target, 1.0 - exp(-24.0 * dt))
	_canvas.queue_redraw()

func _input(event: InputEvent) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			recognizer.touch_down(e.index, e.position, now)
		else:
			recognizer.touch_up(e.index, e.position, now)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		recognizer.touch_move(d.index, d.position, now)

# ------------------------------------------------------------------ visuals

func _paint(c: Control) -> void:
	if GameSettings.illustrated():
		_paint_ill(c)
		return
	var vs := c.size
	for g in [-1, 1]:
		var center: Vector2 = recognizer.left_center if g == -1 else recognizer.right_center
		var pr: float = _pressed[g]
		var r := 92.0 * (1.0 - 0.1 * pr)
		var a := (0.50 + 0.38 * pr) if recognizer.enabled else 0.2
		# ring
		c.draw_arc(center, recognizer.button_radius * 0.98, 0.0, TAU, 40, Color(0.12, 0.12, 0.14, 0.22 + 0.3 * pr), 3.0, true)
		if _hint_special and recognizer.enabled:
			var pulse := 0.5 + 0.5 * sin(_t * 8.0)
			c.draw_arc(center, recognizer.button_radius * 1.02, 0.0, TAU, 40, Color(0.95, 0.72, 0.1, 0.55 + 0.4 * pulse), 6.0, true)
		_draw_glove(c, center, r, float(g), a, pr)
		# swipe hints
		if _show_help and recognizer.enabled:
			var hint_a := 0.42
			var inward := -float(g)
			_arrow(c, center + Vector2(0, -r * 1.28), Vector2(0, -1), hint_a)
			_arrow(c, center + Vector2(inward * r * 1.28, 0), Vector2(inward, 0), hint_a)
	if _show_help and recognizer.enabled:
		var font := ThemeDB.fallback_font
		var col := Color(0.12, 0.12, 0.14, 0.45)
		c.draw_string(font, Vector2(vs.x * 0.5 - 250.0, vs.y - 26.0), "swipe ← → dodge   ↓ duck   hold both = block", HORIZONTAL_ALIGNMENT_CENTER, 500.0, 19, col)

func _arrow(c: Control, p: Vector2, dir: Vector2, a: float) -> void:
	var n := Vector2(-dir.y, dir.x)
	var col := Color(0.12, 0.12, 0.14, a)
	c.draw_line(p - dir * 14.0, p + dir * 12.0, col, 3.0, true)
	c.draw_line(p + dir * 12.0, p + dir * 2.0 + n * 9.0, col, 3.0, true)
	c.draw_line(p + dir * 12.0, p + dir * 2.0 - n * 9.0, col, 3.0, true)

func _draw_glove(c: Control, center: Vector2, r: float, side: float, a: float, pr: float) -> void:
	c.draw_set_transform(center, 0.0, Vector2.ONE)
	var ax := Vector2(1, 0)
	# glove silhouette in a local frame, pointing up
	var fist := Pencil.smooth(PackedVector2Array([
		Vector2(-r * 0.78, -r * 0.1), Vector2(-r * 0.7, -r * 0.7), Vector2(-r * 0.2, -r * 1.0), Vector2(r * 0.4, -r * 0.95),
		Vector2(r * 0.85, -r * 0.55), Vector2(r * 0.85, r * 0.15), Vector2(r * 0.6, r * 0.6), Vector2(-r * 0.6, r * 0.6)]), 4, true)
	var tone := 0.34 + 0.2 * pr
	var cuff := PackedVector2Array([Vector2(-r * 0.62, r * 0.62), Vector2(r * 0.62, r * 0.62), Vector2(r * 0.55, r * 1.05), Vector2(-r * 0.55, r * 1.05)])
	# backing disc so the gloves read over any scene
	c.draw_circle(Vector2.ZERO, r * 1.12, Color(0.945, 0.915, 0.86, 0.55 * a))
	Pencil.fill(c, cuff, 0.1, 0.2, Vector2.ZERO, ax, false, 0.6 * a)
	Pencil.fill(c, fist, tone, 0.6 + side * 0.1, Vector2.ZERO, ax, false, 0.8 * a)
	Pencil.outline(c, fist, 3.0, 0.4, 1.0, Color(0.12, 0.12, 0.14, a), true, true)
	Pencil.outline(c, cuff, 2.6, 0.8, 0.8, Color(0.12, 0.12, 0.14, a), true, false)
	var thumb := Pencil.ellipse(Vector2(-side * r * 0.75, -r * 0.1), r * 0.26, r * 0.42, 0.0, 12)
	Pencil.outline(c, thumb, 2.6, 0.2, 0.7, Color(0.12, 0.12, 0.14, a), true, false)
	for i in 3:
		var y := -r * 0.55 + float(i) * r * 0.28
		c.draw_arc(Vector2(r * 0.05, y), r * 0.45, -0.9, 0.9, 8, Color(0.12, 0.12, 0.14, a * 0.7), 2.0, true)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Illustrated skin: the Kid's own glove art inside a bronze ring, readable over the painted arena.
func _paint_ill(c: Control) -> void:
	var vs := c.get_viewport().get_visible_rect().size
	for g in [-1, 1]:
		var center: Vector2 = recognizer.left_center if g == -1 else recognizer.right_center
		var pr: float = _pressed[g]
		var en := recognizer.enabled
		var a := (0.62 + 0.33 * pr) if en else 0.25
		var rr := recognizer.button_radius
		c.draw_circle(center, rr * 0.82, Color(0.05, 0.03, 0.02, 0.30 * a))
		c.draw_arc(center, rr * 0.82, 0.0, TAU, 48, Color(0.80, 0.60, 0.30, 0.55 * a + 0.3 * pr), 4.0, true)
		if _hint_special and en:
			var pulse := 0.5 + 0.5 * sin(_t * 8.0)
			c.draw_arc(center, rr * 0.90, 0.0, TAU, 48, Color(1.0, 0.75, 0.15, 0.55 + 0.4 * pulse), 7.0, true)
		var tex := HybridAssets.tex(HybridAssets.part("kid/glove_l" if g == -1 else "kid/glove_r").tex)
		if tex != null:
			var s := (rr * 1.05) / float(tex.get_width()) * (1.0 - 0.10 * pr)
			c.draw_set_transform(center, -0.35 * float(g) + PI * 0.0, Vector2(s, s))
			c.draw_texture(tex, -Vector2(tex.get_width(), tex.get_height()) * 0.5, Color(1, 1, 1, a))
			c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if _show_help and en:
			var inward := -float(g)
			_arrow_ill(c, center + Vector2(0, -rr * 1.0), Vector2(0, -1), 0.7)
			_arrow_ill(c, center + Vector2(inward * rr * 1.0, 0), Vector2(inward, 0), 0.7)
	if _show_help and recognizer.enabled and _t < 30.0:
		HudArt.text(c, "tap = jab   swipe in = hook   swipe up = uppercut   swipe ← → dodge   ↓ duck   hold both = block",
			Vector2(vs.x * 0.5 - 420.0, vs.y - 18.0), 17, Color(0.96, 0.9, 0.78, 0.85), HudArt.ui(), Color(0.05, 0.03, 0.02, 0.8), 4, HORIZONTAL_ALIGNMENT_CENTER, 840.0)

func _arrow_ill(c: Control, p: Vector2, dir: Vector2, a: float) -> void:
	var n := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array([p + dir * 14.0, p - dir * 2.0 + n * 11.0, p - dir * 2.0 - n * 11.0])
	c.draw_colored_polygon(pts, Color(0.98, 0.9, 0.7, a))
	c.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(0.1, 0.06, 0.03, a), 2.0, true)
