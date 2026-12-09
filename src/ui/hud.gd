class_name HUD
extends CanvasLayer
## All 2D interface: meters, portraits, clock, banners, knockdown count, result + rematch, settings.
## Reads combat state (read-only) and emits intents (`rematch_requested`, `settings_*`). Never changes combat.

signal rematch_requested
signal settings_toggled(open: bool)
signal settings_changed

var _mm: MatchManager
var _views: Array = [null, null]
var _canvas: _Canvas
var _t: float = 0.0
var _disp_health: Array[float] = [1.0, 1.0]
var _trail_health: Array[float] = [1.0, 1.0]
var _disp_stam: Array[float] = [1.0, 1.0]
var _banner: Dictionary = {}
var _count: int = 0
var _count_fid: int = -1
var _count_pulse: float = 0.0
var _result: Dictionary = {}
var _result_t: float = 0.0
var _settings_open: bool = false
var _drag_slider: String = ""
var _rematch_rect := Rect2()
var _gear_rect := Rect2()
var _resume_rect := Rect2()
var _haptic_rect := Rect2()
var _slider_rects: Dictionary = {}
var special_flash: float = 0.0
var _flash: Array[float] = [0.0, 0.0]

class _Canvas extends Control:
	var hud: HUD
	func _ready() -> void:
		material = Pencil.material()
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
	func _draw() -> void:
		hud._paint(self)

func _ready() -> void:
	layer = 10
	_canvas = _Canvas.new()
	_canvas.hud = self
	add_child(_canvas)

func bind(mm: MatchManager, player_view: CharacterView, opp_view: CharacterView) -> void:
	_mm = mm
	_views = [player_view, opp_view]
	mm.banner.connect(show_banner)
	mm.count_changed.connect(func(fid, n): _count = n; _count_fid = fid; _count_pulse = 1.0)
	mm.match_finished.connect(func(r): _result = r; _result_t = 0.0)
	mm.state_changed.connect(_on_state)

func _on_state(s: int) -> void:
	if s == MatchManager.State.FIGHT or s == MatchManager.State.INTRO:
		_count = 0
	if s == MatchManager.State.INTRO and _mm.round_no == 1:
		_result = {}

func rebind_match(mm: MatchManager) -> void:
	_mm = mm

func reset() -> void:
	_result = {}
	_count = 0
	_banner = {}
	_disp_health = [1.0, 1.0]
	_trail_health = [1.0, 1.0]
	_disp_stam = [1.0, 1.0]

func show_banner(main_text: String, sub: String, seconds: float) -> void:
	_banner = {"main": main_text, "sub": sub, "t": 0.0, "dur": seconds}

func flash(fid: int, amount: float = 1.0) -> void:
	_flash[fid] = amount

func is_modal() -> bool:
	return _settings_open or not _result.is_empty()

func _process(dt: float) -> void:
	_t += dt
	if _mm == null:
		return
	for i in 2:
		var f := _mm.combat.fighters[i]
		_disp_health[i] = lerpf(_disp_health[i], f.health01(), 1.0 - exp(-14.0 * dt))
		if _trail_health[i] > _disp_health[i]:
			_trail_health[i] = move_toward(_trail_health[i], _disp_health[i], dt * 0.22)
		else:
			_trail_health[i] = _disp_health[i]
		_disp_stam[i] = lerpf(_disp_stam[i], f.stamina01(), 1.0 - exp(-10.0 * dt))
		_flash[i] = move_toward(_flash[i], 0.0, dt * 3.0)
	if not _banner.is_empty():
		_banner.t += dt
		if _banner.t > _banner.dur:
			_banner = {}
	_count_pulse = move_toward(_count_pulse, 0.0, dt * 2.5)
	if not _result.is_empty():
		_result_t += dt
	_canvas.queue_redraw()

# ------------------------------------------------------------------ input

func _input(event: InputEvent) -> void:
	var pos := Vector2.ZERO
	var down := false
	var up := false
	var drag := false
	if event is InputEventScreenTouch:
		pos = (event as InputEventScreenTouch).position
		down = (event as InputEventScreenTouch).pressed
		up = not down
	elif event is InputEventScreenDrag:
		pos = (event as InputEventScreenDrag).position
		drag = true
	else:
		return
	if down:
		if _settings_open:
			_settings_press(pos)
		elif _result.is_empty() and _gear_rect.has_point(pos):
			set_settings_open(true)
		elif not _result.is_empty() and _result_t > 0.6 and _rematch_rect.has_point(pos):
			rematch_requested.emit()
	elif drag and _drag_slider != "":
		_set_slider(_drag_slider, pos)
	elif up:
		_drag_slider = ""

func set_settings_open(open: bool) -> void:
	_settings_open = open
	if not open:
		GameSettings.save_settings()
	settings_toggled.emit(open)

func _settings_press(pos: Vector2) -> void:
	if _resume_rect.has_point(pos):
		set_settings_open(false)
		return
	if _haptic_rect.has_point(pos):
		GameSettings.haptics = not GameSettings.haptics
		settings_changed.emit()
		return
	for k in _slider_rects:
		if (_slider_rects[k] as Rect2).grow(18.0).has_point(pos):
			_drag_slider = k
			_set_slider(k, pos)
			return

func _set_slider(k: String, pos: Vector2) -> void:
	var r: Rect2 = _slider_rects[k]
	var v := clampf((pos.x - r.position.x) / r.size.x, 0.0, 1.0)
	if k == "sfx":
		GameSettings.sfx = v
	else:
		GameSettings.crowd = v
	settings_changed.emit()

# ------------------------------------------------------------------ painting helpers

static func _ramp(x: float) -> Color:
	# red (danger) -> yellow -> green, coloured-pencil tones
	var red := Color(0.78, 0.18, 0.14)
	var yel := Color(0.90, 0.73, 0.14)
	var grn := Color(0.28, 0.62, 0.22)
	if x < 0.3:
		return red
	if x < 0.55:
		return red.lerp(yel, (x - 0.3) / 0.25)
	if x < 0.75:
		return yel.lerp(grn, (x - 0.55) / 0.2)
	return grn

func _hatch_rect(c: Control, r: Rect2, col: Color, spacing: float = 6.0, w: float = 2.2) -> void:
	if r.size.x <= 1.0:
		return
	var segs := PackedVector2Array()
	var h := r.size.y
	var x0 := r.position.x - h
	while x0 < r.end.x:
		var tmin := maxf(0.0, (r.position.x - x0) / h)
		var tmax := minf(1.0, (r.end.x - x0) / h)
		if tmin < tmax:
			segs.append(Vector2(x0 + tmin * h, r.end.y - tmin * h))
			segs.append(Vector2(x0 + tmax * h, r.end.y - tmax * h))
		x0 += spacing
	c.draw_multiline(segs, col, w, true)

func _text(c: Control, s: String, pos: Vector2, size: int, col: Color, outline: Color = Color(0.97, 0.94, 0.86, 0.95), align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	var font := ThemeDB.fallback_font
	if outline.a > 0.0:
		c.draw_string_outline(font, pos, s, align, width, size, maxi(4, size / 7), outline)
	c.draw_string(font, pos, s, align, width, size, col)

## Soft drop shadow that lifts HUD cards off the busy arena.
func _drop(c: Control, r: Rect2, off: float = 5.0) -> void:
	c.draw_rect(Rect2(r.position + Vector2(off, off), r.size), Color(0.02, 0.02, 0.06, 0.28))
	c.draw_rect(Rect2(r.position + Vector2(off * 0.5, off * 0.5), r.size), Color(0.02, 0.02, 0.06, 0.22))

func _bar(c: Control, r: Rect2, v: float, trail: float, flip: bool, colored: bool, base_col: Color, flash: float) -> void:
	var paper := Color(0.97, 0.95, 0.89, 0.96)
	_drop(c, r, 4.0)
	c.draw_rect(r, paper)
	c.draw_rect(Rect2(r.position + Vector2(3, 3), r.size - Vector2(6, 6)), Color(0.09, 0.09, 0.14, 0.92))
	var inner := r.grow(-3.0)
	var fw := inner.size.x * clampf(v, 0.0, 1.0)
	var tw := inner.size.x * clampf(trail, 0.0, 1.0)
	var fr := Rect2(inner.position, Vector2(fw, inner.size.y))
	var tr := Rect2(inner.position, Vector2(tw, inner.size.y))
	if flip:
		fr.position.x = inner.end.x - fw
		tr.position.x = inner.end.x - tw
	if tw > fw:
		var t2 := tr
		if flip:
			t2.size.x = tw - fw
		else:
			t2.position.x = inner.position.x + fw
			t2.size.x = tw - fw
		c.draw_rect(t2, Color(0.96, 0.78, 0.62, 0.95))          # recent damage: pale warm "bruise" trail
	# one colour for the whole fill (by how much is LEFT), coloured-pencil body + glossy enamel highlight
	var col := _ramp(clampf(v, 0.0, 1.0)) if colored else base_col
	if fr.size.x > 0.5:
		var lo := Color(col.r * 0.62, col.g * 0.62, col.b * 0.62)
		var hi := col.lerp(Color(1, 1, 1), 0.18)
		var p := PackedVector2Array([fr.position, Vector2(fr.end.x, fr.position.y), fr.end, Vector2(fr.position.x, fr.end.y)])
		c.draw_polygon(p, PackedColorArray([hi, hi, lo, lo]))
		_hatch_rect(c, fr, Color(lo.r * 0.8, lo.g * 0.8, lo.b * 0.8, 0.35), 5.0, 1.4)
		var gl := Rect2(fr.position + Vector2(2, 2), Vector2(maxf(fr.size.x - 4.0, 0.0), fr.size.y * 0.30))
		c.draw_rect(gl, Color(1, 1, 1, 0.32))
	# segment ticks (every 10%)
	if inner.size.x > 200.0:
		for k in range(1, 10):
			var tx := inner.position.x + inner.size.x * float(k) / 10.0
			c.draw_line(Vector2(tx, inner.position.y + inner.size.y * 0.55), Vector2(tx, inner.end.y), Color(0.05, 0.05, 0.1, 0.45), 2.0)
	if flash > 0.0:
		c.draw_rect(inner, Color(1, 1, 1, 0.5 * flash))
	Pencil.outline(c, PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), 3.2, 0.5, 1.2)

func _portrait(c: Control, fid: int, rect: Rect2) -> void:
	_drop(c, rect, 6.0)
	# corner-coloured card (blue corner = Kid, red corner = Bruno) with a spotlight behind the head
	var accent := Color(0.22, 0.36, 0.66) if fid == 0 else Color(0.62, 0.16, 0.14)
	var deep := Color(accent.r * 0.35, accent.g * 0.35, accent.b * 0.4)
	var rp := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	c.draw_polygon(rp, PackedColorArray([accent, accent, deep, deep]))
	var ctr0 := rect.get_center() + Vector2(0, -6)
	for k in 6:
		c.draw_circle(ctr0, rect.size.x * (0.48 - 0.06 * float(k)), Color(1.0, 0.95, 0.82, 0.07))
	var v: CharacterView = _views[fid]
	if v != null:
		var k := 0.62 if fid == 0 else 0.60
		var P: CharacterParams = v.params
		var ctr := rect.get_center() + Vector2(0, 6)
		var e: Dictionary = v.anim.pose.expr.duplicate()
		FaceRenderer.draw_front(c, P, v.cond, e, ctr, v.anim.pose.head_tilt * 0.5, k, _t)
		# neck + shoulders stub so the face sits in a bust
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	Pencil.outline(c, PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]), 4.0, 0.9 + float(fid), 1.4)

func _slab(c: Control, r: Rect2, tilt: float = 0.0) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y + tilt), r.end, Vector2(r.position.x, r.end.y - tilt)])
	c.draw_colored_polygon(Pencil.translate_poly(pts, Vector2(6, 6)), Color(0.02, 0.02, 0.06, 0.3))
	c.draw_colored_polygon(pts, Color(0.97, 0.95, 0.89, 0.96))
	Pencil.fill(c, pts, 0.18, 0.4, r.position, Vector2(1, 0), false, 0.5)
	Pencil.outline(c, pts, 3.4, 1.7, 1.3)

# ------------------------------------------------------------------ main paint

func _paint(c: Control) -> void:
	if _mm == null:
		return
	var vs := get_viewport().get_visible_rect().size
	var f0 := _mm.combat.fighters[0]
	var f1 := _mm.combat.fighters[1]
	var margin := 16.0
	# ---- left (player)
	var pr := Rect2(margin, 12.0, 142.0, 142.0)
	_portrait(c, 0, pr)
	var bx := pr.end.x + 18.0
	_text(c, "KID", Vector2(bx, 28.0), 26, Color(0.1, 0.1, 0.12), Color(0.97, 0.94, 0.86, 0.95))
	_bar(c, Rect2(bx, 38.0, 380.0, 32.0), _disp_health[0], _trail_health[0], false, true, Color.WHITE, _flash[0])
	_bar(c, Rect2(bx, 78.0, 250.0, 17.0), _disp_stam[0], _disp_stam[0], false, false, Color(0.2, 0.45, 0.78), 0.0)
	_text(c, "STAMINA", Vector2(bx + 258.0, 93.0), 18, Color(0.1, 0.1, 0.12), Color(0.97, 0.94, 0.86, 0.9))
	var sp := clampf(f0.special / 100.0, 0.0, 1.0)
	var ready := sp >= 0.999
	var sr := Rect2(bx, 102.0, 200.0, 14.0)
	_bar(c, sr, sp, sp, false, false, Color(0.92, 0.66, 0.12), 0.0 if not ready else 0.35 + 0.35 * sin(_t * 9.0))
	if ready:
		_text(c, "SPECIAL!", Vector2(bx + 208.0, 116.0), 20, Color(0.75, 0.45, 0.0), Color(0.97, 0.94, 0.86, 0.95))
	# ---- right (opponent)
	var orr := Rect2(vs.x - margin - 142.0, 12.0, 142.0, 142.0)
	_portrait(c, 1, orr)
	var ox := orr.position.x - 18.0
	_text(c, "BRUNO BLADE", Vector2(ox - 380.0, 28.0), 26, Color(0.1, 0.1, 0.12), Color(0.97, 0.94, 0.86, 0.95), HORIZONTAL_ALIGNMENT_RIGHT, 380.0)
	_bar(c, Rect2(ox - 380.0, 38.0, 380.0, 32.0), _disp_health[1], _trail_health[1], true, true, Color.WHITE, _flash[1])
	_bar(c, Rect2(ox - 250.0, 78.0, 250.0, 17.0), _disp_stam[1], _disp_stam[1], true, false, Color(0.2, 0.45, 0.78), 0.0)
	_text(c, "STAMINA", Vector2(ox - 250.0 - 100.0, 93.0), 18, Color(0.1, 0.1, 0.12), Color(0.97, 0.94, 0.86, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, 92.0)
	# ---- knockdown pips
	for i in 2:
		var kd := _mm.combat.fighters[i].knockdowns
		for k in kd:
			var px := (bx + 300.0 + float(k) * 20.0) if i == 0 else (ox - 300.0 - float(k) * 20.0)
			c.draw_circle(Vector2(px, 104.0), 7.0, Color(0.78, 0.18, 0.14))
			c.draw_arc(Vector2(px, 104.0), 7.0, 0.0, TAU, 12, Color(0.1, 0.1, 0.12), 2.0, true)
	# ---- clock
	var cx := vs.x * 0.5
	var slab := Rect2(cx - 92.0, 10.0, 184.0, 96.0)
	_slab(c, slab, 3.0)
	_text(c, "ROUND %d" % _mm.round_no, Vector2(cx - 92.0, 42.0), 27, Color(0.1, 0.1, 0.12), Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER, 184.0)
	var secs := int(ceilf(_mm.clock))
	_text(c, "%d:%02d" % [secs / 60, secs % 60], Vector2(cx - 92.0, 94.0), 52, Color(0.1, 0.1, 0.12), Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER, 184.0)
	# ---- gear
	_gear_rect = Rect2(cx - 28.0, 114.0, 56.0, 46.0)
	c.draw_circle(_gear_rect.get_center(), 19.0, Color(0.97, 0.95, 0.89, 0.8))
	for i in 8:
		var a := TAU * float(i) / 8.0
		var d := Vector2(cos(a), sin(a))
		c.draw_line(_gear_rect.get_center() + d * 15.0, _gear_rect.get_center() + d * 22.0, Color(0.1, 0.1, 0.12, 0.8), 5.0, true)
	c.draw_arc(_gear_rect.get_center(), 15.0, 0.0, TAU, 20, Color(0.1, 0.1, 0.12, 0.9), 3.0, true)
	c.draw_arc(_gear_rect.get_center(), 6.0, 0.0, TAU, 12, Color(0.1, 0.1, 0.12, 0.9), 3.0, true)
	# ---- banner / count
	_paint_banner(c, vs)
	if _count > 0 and _mm.state == MatchManager.State.COUNT:
		var s := 1.0 + 0.5 * _count_pulse
		c.draw_set_transform(Vector2(cx, 330.0), -0.05, Vector2(s, s))
		_text(c, str(_count), Vector2(-100, 60), 170, Color(0.78, 0.16, 0.12), Color(0.97, 0.94, 0.86, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 200.0)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var who := "GET UP!" if _count_fid == 0 else "COUNTING..."
		_text(c, who, Vector2(cx - 200.0, 420.0), 28, Color(0.1, 0.1, 0.12), Color(0.97, 0.94, 0.86, 0.95), HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	# ---- result
	if not _result.is_empty():
		_paint_result(c, vs)
	if _settings_open:
		_paint_settings(c, vs)

func _paint_banner(c: Control, vs: Vector2) -> void:
	if _banner.is_empty():
		return
	var u: float = _banner.t / _banner.dur
	var pop := 1.0 + 0.35 * pow(maxf(0.0, 1.0 - _banner.t * 5.0), 2.0)
	var a := 1.0 - maxf(0.0, (u - 0.75) / 0.25)
	var size := 120
	var cx := vs.x * 0.5
	c.draw_set_transform(Vector2(cx, 300.0), -0.04, Vector2(pop, pop))
	_text(c, _banner.main, Vector2(-420, 40), size, Color(0.76, 0.14, 0.1, a), Color(0.97, 0.94, 0.86, a), HORIZONTAL_ALIGNMENT_CENTER, 840.0)
	if _banner.sub != "":
		_text(c, _banner.sub, Vector2(-420, 90), 36, Color(0.1, 0.1, 0.12, a), Color(0.97, 0.94, 0.86, a), HORIZONTAL_ALIGNMENT_CENTER, 840.0)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _paint_result(c: Control, vs: Vector2) -> void:
	var u := clampf(_result_t / 0.5, 0.0, 1.0)
	c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.1, 0.1, 0.12, 0.45 * u))
	var w: int = _result.get("winner", -1)
	var title := "YOU WIN!" if w == 0 else ("YOU LOSE" if w == 1 else "DRAW")
	var method: String = _result.get("method", "")
	var sub := ""
	match method:
		"KO": sub = "K.O. in round %d" % int(_result.get("round", 1))
		"DECISION": sub = "Won on points" if w == 0 else "Lost on points"
		"DRAW": sub = "A dead heat"
	var cx := vs.x * 0.5
	var pop := 1.0 + 0.3 * pow(maxf(0.0, 1.0 - _result_t * 3.0), 2.0)
	c.draw_set_transform(Vector2(cx, 270.0), -0.03, Vector2(pop, pop))
	var col := Color(0.2, 0.55, 0.2) if w == 0 else Color(0.76, 0.14, 0.1)
	_text(c, title, Vector2(-420, 40), 140, col, Color(0.97, 0.94, 0.86), HORIZONTAL_ALIGNMENT_CENTER, 840.0)
	_text(c, sub, Vector2(-420, 100), 40, Color(0.1, 0.1, 0.12), Color(0.97, 0.94, 0.86), HORIZONTAL_ALIGNMENT_CENTER, 840.0)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# rematch button
	var pulse := 1.0 + 0.04 * sin(_t * 5.0)
	_rematch_rect = Rect2(cx - 200.0, 420.0, 400.0, 112.0)
	var rr := _rematch_rect
	var pts := PackedVector2Array([rr.position + Vector2(0, 6), Vector2(rr.end.x, rr.position.y), rr.end - Vector2(0, 6), Vector2(rr.position.x, rr.end.y)])
	c.draw_set_transform(rr.get_center(), 0.0, Vector2(pulse, pulse))
	var local := PackedVector2Array()
	for p in pts:
		local.append(p - rr.get_center())
	c.draw_colored_polygon(local, Color(0.97, 0.95, 0.89, 0.97))
	Pencil.fill(c, local, 0.28, 0.2, Vector2.ZERO, Vector2(1, 0), false, 0.6, 1.0)
	Pencil.outline(c, local, 5.0, 2.2, 1.4)
	_text(c, "REMATCH", Vector2(-200, 24), 66, Color(0.1, 0.1, 0.12), Color(0.97, 0.94, 0.86, 0.95), HORIZONTAL_ALIGNMENT_CENTER, 400.0)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_text(c, "tap REMATCH  •  or press R", Vector2(cx - 250.0, 572.0), 22, Color(0.97, 0.94, 0.86), Color(0.1, 0.1, 0.12, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 500.0)

func _paint_settings(c: Control, vs: Vector2) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.1, 0.1, 0.12, 0.5))
	var box := Rect2(vs.x * 0.5 - 300.0, 120.0, 600.0, 440.0)
	var pts := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
	c.draw_colored_polygon(pts, Color(0.97, 0.95, 0.89, 0.98))
	Pencil.outline(c, pts, 5.0, 3.1, 1.4)
	_text(c, "PAUSED", Vector2(box.position.x, box.position.y + 64.0), 56, Color(0.1, 0.1, 0.12), Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
	var rows := [["sfx", "SOUND FX", GameSettings.sfx], ["crowd", "CROWD", GameSettings.crowd]]
	var y := box.position.y + 130.0
	for row in rows:
		_text(c, row[1], Vector2(box.position.x + 40.0, y + 8.0), 28, Color(0.1, 0.1, 0.12), Color(0, 0, 0, 0))
		var tr := Rect2(box.position.x + 250.0, y - 12.0, 300.0, 24.0)
		_slider_rects[row[0]] = tr
		c.draw_rect(tr, Color(0.85, 0.82, 0.74))
		c.draw_rect(Rect2(tr.position, Vector2(tr.size.x * float(row[2]), tr.size.y)), Color(0.28, 0.5, 0.75, 0.8))
		_hatch_rect(c, Rect2(tr.position, Vector2(tr.size.x * float(row[2]), tr.size.y)), Color(0.15, 0.3, 0.5, 0.9), 6.0, 2.0)
		Pencil.outline(c, PackedVector2Array([tr.position, Vector2(tr.end.x, tr.position.y), tr.end, Vector2(tr.position.x, tr.end.y)]), 3.0, 4.2, 1.0)
		c.draw_circle(Vector2(tr.position.x + tr.size.x * float(row[2]), tr.get_center().y), 18.0, Color(0.97, 0.95, 0.89))
		c.draw_arc(Vector2(tr.position.x + tr.size.x * float(row[2]), tr.get_center().y), 18.0, 0.0, TAU, 20, Color(0.1, 0.1, 0.12), 3.5, true)
		y += 80.0
	_text(c, "HAPTICS", Vector2(box.position.x + 40.0, y + 8.0), 28, Color(0.1, 0.1, 0.12), Color(0, 0, 0, 0))
	_haptic_rect = Rect2(box.position.x + 250.0, y - 24.0, 130.0, 48.0)
	var on := GameSettings.haptics
	c.draw_rect(_haptic_rect, Color(0.3, 0.6, 0.25, 0.8) if on else Color(0.8, 0.77, 0.7))
	Pencil.outline(c, PackedVector2Array([_haptic_rect.position, Vector2(_haptic_rect.end.x, _haptic_rect.position.y), _haptic_rect.end, Vector2(_haptic_rect.position.x, _haptic_rect.end.y)]), 3.0, 5.2, 1.0)
	_text(c, "ON" if on else "OFF", _haptic_rect.position + Vector2(0, 36.0), 30, Color(0.1, 0.1, 0.12), Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER, _haptic_rect.size.x)
	_resume_rect = Rect2(box.position.x + 150.0, box.end.y - 100.0, 300.0, 70.0)
	c.draw_rect(_resume_rect, Color(0.92, 0.88, 0.8))
	Pencil.outline(c, PackedVector2Array([_resume_rect.position, Vector2(_resume_rect.end.x, _resume_rect.position.y), _resume_rect.end, Vector2(_resume_rect.position.x, _resume_rect.end.y)]), 4.0, 6.0, 1.2)
	_text(c, "RESUME", _resume_rect.position + Vector2(0, 50.0), 40, Color(0.1, 0.1, 0.12), Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER, _resume_rect.size.x)
