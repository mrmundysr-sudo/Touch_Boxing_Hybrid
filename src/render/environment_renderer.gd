class_name EnvironmentRenderer
extends Node2D
## Procedural arena: spotlights, hatched audience, ring posts, ropes and canvas floor.
## Drawn ONCE into a SubViewport (UPDATE_ONCE) and shown as a single sprite; only the light glow, a
## few waving fans and a subtle "paper boil" shimmer are animated. Layout is in 1280x720 logical px,
## extended horizontally (BAKE_X0..BAKE_X1) so wide phone screens never see an edge.

const BAKE_X0 := -380.0
const BAKE_X1 := 1660.0
const BAKE_SCALE := 1.35

var _vp: SubViewport
var _sprite: Sprite2D
var _glow: Node2D
var _fans: Node2D
var _t: float = 0.0
var crowd_energy: float = 0.0          # 0..1 set by the presentation layer (cheers on hits / knockdowns)
var crowd_pulse: float = 0.0

class Painter extends Node2D:
	var outer: EnvironmentRenderer
	func _ready() -> void:
		material = Pencil.material()
	func _draw() -> void:
		outer._paint(self)

func build() -> void:
	var w := int((BAKE_X1 - BAKE_X0) * BAKE_SCALE)
	var h := int(740.0 * BAKE_SCALE)
	_vp = SubViewport.new()
	_vp.size = Vector2i(w, h)
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(_vp)
	var painter := Painter.new()
	painter.outer = self
	painter.scale = Vector2(BAKE_SCALE, BAKE_SCALE)
	painter.position = Vector2(-BAKE_X0 * BAKE_SCALE, 10.0 * BAKE_SCALE)
	_vp.add_child(painter)
	_sprite = Sprite2D.new()
	_sprite.texture = _vp.get_texture()
	_sprite.centered = false
	_sprite.scale = Vector2(1.0 / BAKE_SCALE, 1.0 / BAKE_SCALE)
	_sprite.position = Vector2(BAKE_X0, -10.0)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_sprite)
	_glow = Node2D.new()
	_glow.set_script(preload("res://src/render/light_glow.gd"))
	add_child(_glow)
	_fans = Node2D.new()
	_fans.set_script(preload("res://src/render/crowd_fans.gd"))
	add_child(_fans)

func _process(dt: float) -> void:
	_t += dt
	# paper-boil shimmer: the whole backdrop trembles a hair, like a redrawn pencil sketch
	var f := int(_t * 8.0)
	_sprite.position = Vector2(BAKE_X0, -10.0) + Pencil.jit(1, float(f) * 0.37, 1.4)
	crowd_energy = move_toward(crowd_energy, 0.0, dt * 0.35)
	crowd_pulse = move_toward(crowd_pulse, 0.0, dt * 1.2)
	_glow.set("energy", crowd_energy)
	_fans.set("energy", crowd_energy)
	_glow.set("t", _t)
	_fans.set("t", _t)

func cheer(amount: float) -> void:
	crowd_energy = clampf(crowd_energy + amount, 0.0, 1.0)

# ------------------------------------------------------------------ the picture
# Value plan (what makes it read): a deep night-blue arena -> a hazy, warm, low-contrast crowd that gets
# a little crisper toward the ring -> bright light shafts converging on the ring -> a pale, spotlit canvas.
# The fighters are the only full-contrast, fully-coloured things on screen.

const LAMPS := [140.0, 400.0, 640.0, 880.0, 1140.0]
const RING_C := Vector2(640, 600)

func _paint(c: CanvasItem) -> void:
	var o := Vector2.ZERO
	var ax := Vector2(1, 0)
	c.draw_rect(Rect2(BAKE_X0 - 20, -40, BAKE_X1 - BAKE_X0 + 40, 800), Pencil.PAPER)
	# night arena: deep wash, lighter toward the horizon glow behind the crowd
	Pencil.wash = Pencil.W_ARENA
	var back := PackedVector2Array([Vector2(BAKE_X0, -40), Vector2(BAKE_X1, -40), Vector2(BAKE_X1, 520), Vector2(BAKE_X0, 520)])
	Pencil.fill(c, back, 0.74, 0.21, o, ax)
	Pencil.wash = Pencil.W_NONE
	_grad_rect(c, Rect2(BAKE_X0, -40, BAKE_X1 - BAKE_X0, 200), Color(0.05, 0.05, 0.09, 0.55), Color(0.05, 0.05, 0.09, 0.0))
	_grad_rect(c, Rect2(BAKE_X0, 150, BAKE_X1 - BAKE_X0, 200), Color(0.95, 0.80, 0.60, 0.0), Color(0.95, 0.80, 0.60, 0.16))
	# upper-tier balcony rail + exit signs far away (scale cues)
	c.draw_line(Vector2(BAKE_X0, 168), Vector2(BAKE_X1, 172), Color(0.08, 0.08, 0.12, 0.6), 3.0, true)
	for ex in [-220.0, 1500.0]:
		c.draw_rect(Rect2(ex, 120, 46, 18), Color(0.45, 0.85, 0.55, 0.55))
		c.draw_rect(Rect2(ex + 4, 124, 38, 10), Color(0.75, 1.0, 0.8, 0.5))
	_crowd(c)
	# lighting truss
	_truss(c)
	# light shafts converging on the ring (gradient, additive-looking)
	for lx in LAMPS:
		var top := Vector2(lx, 52)
		var tgt := Vector2(lerpf(lx, 640.0, 0.55), 560)
		var dir := (tgt - top).normalized()
		var nrm := Vector2(-dir.y, dir.x)
		var wide := 210.0
		var cone := PackedVector2Array([top - nrm * 16.0, top + nrm * 16.0, tgt + nrm * wide, tgt - nrm * wide])
		var warm := Color(1.0, 0.95, 0.82)
		c.draw_polygon(cone, PackedColorArray([Color(warm, 0.20), Color(warm, 0.20), Color(warm, 0.0), Color(warm, 0.0)]))
		var core := PackedVector2Array([top - nrm * 8.0, top + nrm * 8.0, tgt + nrm * wide * 0.4, tgt - nrm * wide * 0.4])
		c.draw_polygon(core, PackedColorArray([Color(warm, 0.18), Color(warm, 0.18), Color(warm, 0.0), Color(warm, 0.0)]))
	_floor(c)
	_ring(c)
	# side vignette (graphite)
	_grad_rect_h(c, Rect2(BAKE_X0, -40, 380, 820), Color(0.06, 0.06, 0.1, 0.55), Color(0.06, 0.06, 0.1, 0.0))
	_grad_rect_h(c, Rect2(BAKE_X1 - 380, -40, 380, 820), Color(0.06, 0.06, 0.1, 0.0), Color(0.06, 0.06, 0.1, 0.55))

func _grad_rect(c: CanvasItem, r: Rect2, top: Color, bot: Color) -> void:
	var p := PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)])
	c.draw_polygon(p, PackedColorArray([top, top, bot, bot]))

func _grad_rect_h(c: CanvasItem, r: Rect2, left: Color, right: Color) -> void:
	var p := PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)])
	c.draw_polygon(p, PackedColorArray([left, right, right, left]))

func _truss(c: CanvasItem) -> void:
	var ink := Color(0.07, 0.07, 0.1)
	c.draw_line(Vector2(BAKE_X0, 22), Vector2(BAKE_X1, 22), ink, 4.0, true)
	c.draw_line(Vector2(BAKE_X0, 40), Vector2(BAKE_X1, 40), ink, 4.0, true)
	var x := BAKE_X0
	var k := 0
	while x < BAKE_X1:
		c.draw_line(Vector2(x, 22), Vector2(x + 22, 40), ink, 2.0, true)
		c.draw_line(Vector2(x + 22, 40), Vector2(x + 44, 22), ink, 2.0, true)
		x += 44.0
		k += 1
	for lx in LAMPS:
		# can light: dark housing, bright lens
		var house := PackedVector2Array([Vector2(lx - 26, 30), Vector2(lx + 26, 30), Vector2(lx + 22, 58), Vector2(lx - 22, 58)])
		Pencil.wash = Pencil.W_METAL
		Pencil.part(c, house, 0.82, 0.4, lx * 0.01, Vector2(lx, 44), Vector2(1, 0), Vector2(-0.5, -0.5), 5.0, 2.0)
		Pencil.wash = Pencil.W_NONE
		c.draw_colored_polygon(Pencil.ellipse(Vector2(lx, 58), 22, 7, 0.0, 16), Color(1.0, 0.98, 0.9))

## Spectators: simplified, softly-modelled figures. Back rows sink into a warm haze; the front row is crisper
## and catches a rim of ring light. Clothing gets muted colour variety so it reads as a real crowd.
func _crowd(c: CanvasItem) -> void:
	var rows := [
		{"y": 214.0, "r": 26.0, "step": 50.0, "tone": 0.74, "haze": 0.50},
		{"y": 262.0, "r": 31.0, "step": 57.0, "tone": 0.70, "haze": 0.42},
		{"y": 322.0, "r": 37.0, "step": 66.0, "tone": 0.66, "haze": 0.30},
		{"y": 400.0, "r": 45.0, "step": 78.0, "tone": 0.62, "haze": 0.16},
	]
	var shirts := [Pencil.W_CROWD, Pencil.W_CROWD, Pencil.W_ROPE_BLUE, Pencil.W_CRIMSON, Pencil.W_GOLD, Pencil.W_NONE, Pencil.W_HAIR, Pencil.W_CANVAS]
	var skins := [Pencil.W_CROWD, Pencil.W_SKIN_BRUNO, Pencil.W_SKIN_KID, Pencil.W_CROWD]
	var L := Vector2(-0.35, -0.94)
	var ri := 0
	for row in rows:
		var x: float = BAKE_X0 + 10.0 + float(ri) * 21.0
		var i := 0
		var lw := 1.0 + 0.35 * float(ri)
		var line_col := Color(0.08, 0.08, 0.12, 0.35 + 0.15 * float(ri))
		while x < BAKE_X1:
			var sd := float(ri) * 7.7 + float(i) * 1.31
			var jx := (Pencil.hash01(sd * 3.0) - 0.5) * 14.0
			var jy := (Pencil.hash01(sd * 5.0) - 0.5) * 14.0
			var r: float = float(row.r) * (0.85 + 0.3 * Pencil.hash01(sd))
			var p := Vector2(x + jx, float(row.y) + jy)
			var tone: float = float(row.tone)
			# torso / shoulders
			var body := Pencil.smooth(PackedVector2Array([p + Vector2(-r * 1.55, r * 3.2), p + Vector2(-r * 1.4, r * 1.3), p + Vector2(-r * 0.9, r * 0.85),
				p + Vector2(-r * 0.3, r * 0.75), p + Vector2(r * 0.3, r * 0.75), p + Vector2(r * 0.9, r * 0.85), p + Vector2(r * 1.4, r * 1.3), p + Vector2(r * 1.55, r * 3.2)]), 3, true)
			Pencil.wash = shirts[int(Pencil.hash01(sd * 6.7) * float(shirts.size())) % shirts.size()]
			Pencil.form_fill(c, body, tone + 0.06, 0.55, sd, p, Vector2(1, 0), L)
			Pencil.outline(c, body, lw, sd, 0.6, line_col, true, false)
			# neck shadow
			Pencil.soft_shadow(c, p + Vector2(0, r * 0.95), r * 0.45, r * 0.22, 0.0, 0.6, 0.9, sd + 0.5, p, Vector2(1, 0))
			# head
			var head := Pencil.ellipse(p, r * 0.78, r * 0.95, (Pencil.hash01(sd * 2.2) - 0.5) * 0.3, 14)
			Pencil.wash = skins[int(Pencil.hash01(sd * 9.1) * 4.0) % 4]
			Pencil.form_fill(c, head, tone * 0.85, 0.55, sd + 0.2, p, Vector2(1, 0), L)
			Pencil.wash = Pencil.W_HAIR
			var hh := Pencil.hash01(sd * 4.0)
			if hh > 0.3:            # hair / cap
				var cap := hh > 0.82
				if cap:
					Pencil.wash = shirts[int(hh * 37.0) % shirts.size()]
				var hair := Pencil.smooth(PackedVector2Array([p + Vector2(-r * 0.80, -r * 0.05), p + Vector2(-r * 0.70, -r * 0.72), p + Vector2(0, -r * 1.02),
					p + Vector2(r * 0.70, -r * 0.72), p + Vector2(r * 0.80, -r * 0.05), p + Vector2(r * 0.3, -r * (0.55 if not cap else 0.35)), p + Vector2(-r * 0.3, -r * (0.6 if not cap else 0.35))]), 3, true)
				Pencil.form_fill(c, hair, 0.72 if not cap else tone, 0.4, sd + 0.3, p, Vector2(1, 0), L)
				if cap:
					c.draw_line(p + Vector2(-r * 0.2, -r * 0.33), p + Vector2(r * 1.15, -r * 0.25), Color(0.1, 0.1, 0.14, 0.75), r * 0.16, true)
			Pencil.wash = Pencil.W_NONE
			Pencil.outline(c, head, lw, sd + 0.4, 0.5, line_col, true, false)
			# features: just shadowed sockets and an open mouth for the shouters (no cartoon faces)
			var look := (Pencil.hash01(sd * 8.0) - 0.5) * r * 0.25
			for sgn in [-1.0, 1.0]:
				Pencil.soft_shadow(c, p + Vector2(sgn * r * 0.30 + look, -r * 0.02), r * 0.2, r * 0.12, 0.0, 0.55, 0.9, sd + 1.0 + sgn, p, Vector2(1, 0))
			if Pencil.hash01(sd * 6.0) > 0.55:
				c.draw_colored_polygon(Pencil.ellipse(p + Vector2(look, r * 0.48), r * 0.16, r * 0.2, 0.0, 10), Color(0.12, 0.06, 0.07, 0.75))
			# rim of ring light on the lower ring-facing edge of the front rows
			if ri >= 2:
				var side := 1.0 if p.x < 640.0 else -1.0
				var a0 := PI * 0.5 - side * 1.25
				c.draw_arc(p, r * 0.84, minf(a0, PI * 0.5), maxf(a0, PI * 0.5), 10, Color(1.0, 0.92, 0.75, 0.45), 2.2, true)
			# the odd raised fist
			if Pencil.hash01(sd * 11.0) > 0.8:
				var sx := 1.0 if Pencil.hash01(sd * 12.0) > 0.5 else -1.0
				var arm := Pencil.capsule(p + Vector2(sx * r * 1.15, r * 1.4), p + Vector2(sx * r * 1.55, -r * 1.25), r * 0.30, r * 0.26, 5)
				Pencil.wash = shirts[int(Pencil.hash01(sd * 6.7) * float(shirts.size())) % shirts.size()]
				Pencil.form_fill(c, arm, tone + 0.08, 0.5, sd + 4.0, p, Vector2(0, -1), L)
				Pencil.outline(c, arm, lw, sd + 4.1, 0.5, line_col, true, false)
				var fist := Pencil.ellipse(p + Vector2(sx * r * 1.57, -r * 1.42), r * 0.36, r * 0.38, 0.0, 10)
				Pencil.wash = skins[int(Pencil.hash01(sd * 9.1) * 4.0) % 4]
				Pencil.form_fill(c, fist, tone * 0.8, 0.5, sd + 5.0, p, Vector2(1, 0), L)
				Pencil.wash = Pencil.W_NONE
				Pencil.outline(c, fist, lw, sd + 5.1, 0.5, line_col, true, false)
			x += float(row.step) * (0.9 + 0.2 * Pencil.hash01(sd * 2.0))
			i += 1
		Pencil.wash = Pencil.W_NONE
		# atmospheric haze between rows: pushes everything behind it back in space
		var hz: float = row.haze
		if hz > 0.0:
			_grad_rect(c, Rect2(BAKE_X0, float(row.y) - 80.0, BAKE_X1 - BAKE_X0, 200.0), Color(0.20, 0.20, 0.30, hz * 0.2), Color(0.20, 0.20, 0.30, hz))
		ri += 1
	# the whole audience sits in the dark, outside the ring lights
	_grad_rect(c, Rect2(BAKE_X0, 150, BAKE_X1 - BAKE_X0, 310), Color(0.10, 0.10, 0.18, 0.30), Color(0.10, 0.10, 0.18, 0.22))
	# barrier wall between ringside and the seats
	Pencil.wash = Pencil.W_ARENA
	var wall := PackedVector2Array([Vector2(BAKE_X0, 452), Vector2(BAKE_X1, 452), Vector2(BAKE_X1, 520), Vector2(BAKE_X0, 520)])
	Pencil.fill(c, wall, 0.86, 0.17, Vector2(0, 480), Vector2(1, 0))
	Pencil.wash = Pencil.W_NONE
	c.draw_line(Vector2(BAKE_X0, 452), Vector2(BAKE_X1, 452), Color(0.95, 0.85, 0.65, 0.35), 2.0, true)

func _floor(c: CanvasItem) -> void:
	var ax := Vector2(1, 0)
	# ring canvas: a big trapezoid in perspective, pale blue-grey, spotlit in the middle
	var canvas := PackedVector2Array([Vector2(60, 470), Vector2(1220, 470), Vector2(BAKE_X1 + 200, 800), Vector2(BAKE_X0 - 200, 800)])
	Pencil.wash = Pencil.W_CANVAS
	Pencil.fill(c, canvas, 0.14, 0.9, Vector2(640, 600), ax)
	Pencil.wash = Pencil.W_NONE
	# spotlight pool: bright warm centre fading out (triangle fan)
	_pool(c, RING_C + Vector2(0, -10), 560.0, 120.0, Color(1.0, 0.97, 0.88, 0.55), Color(1.0, 0.97, 0.88, 0.0))
	# far edge falls into shadow
	_grad_rect(c, Rect2(BAKE_X0, 470, BAKE_X1 - BAKE_X0, 40), Color(0.12, 0.12, 0.2, 0.35), Color(0.12, 0.12, 0.2, 0.0))
	# canvas seams receding to the vanishing point (very faint)
	for i in 13:
		var u := float(i) / 12.0
		var bx := lerpf(BAKE_X0 - 200.0, BAKE_X1 + 200.0, u)
		var tx := lerpf(60.0, 1220.0, u)
		Pencil.stroke(c, Vector2(tx, 470), Vector2(bx, 800), 1.0, 3.0 + u, 0.12, 0.6)
	# centre-ring logo, painted on the canvas in perspective
	c.draw_set_transform(RING_C + Vector2(0, -6), 0.0, Vector2(1.0, 0.26))
	c.draw_arc(Vector2.ZERO, 250.0, 0.0, TAU, 64, Color(0.70, 0.18, 0.15, 0.28), 14.0, true)
	c.draw_arc(Vector2.ZERO, 222.0, 0.0, TAU, 64, Color(0.70, 0.18, 0.15, 0.18), 4.0, true)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# contact shadows under each fighter position
	Pencil.fill(c, Pencil.ellipse(Vector2(470, 640), 250, 48, 0.0, 20), 0.6, 0.31, Vector2(470, 640), ax, false, 0.30)
	Pencil.fill(c, Pencil.ellipse(Vector2(820, 600), 330, 55, 0.0, 20), 0.6, 0.41, Vector2(820, 600), ax, false, 0.36)
	# ring apron edge
	Pencil.stroke(c, Vector2(60, 470), Vector2(1220, 470), 3.0, 1.0, 0.9, 0.8)

func _pool(c: CanvasItem, ctr: Vector2, rx: float, ry: float, inner: Color, outer: Color) -> void:
	var n := 28
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		c.draw_polygon(PackedVector2Array([ctr, ctr + Vector2(cos(a0) * rx, sin(a0) * ry), ctr + Vector2(cos(a1) * rx, sin(a1) * ry)]),
			PackedColorArray([inner, outer, outer]))

func _ring(c: CanvasItem) -> void:
	var ax := Vector2(1, 0)
	# far ropes (behind the fighters): red / white / blue with a gentle sag
	var yl := [372.0, 414.0, 456.0]
	var rope_w := [Pencil.W_ROPE_RED, Pencil.W_ROPE_WHITE, Pencil.W_ROPE_BLUE]
	for k in 3:
		var y: float = yl[k]
		var pts := PackedVector2Array()
		for i in 17:
			var u := float(i) / 16.0
			pts.append(Vector2(lerpf(150.0, 1130.0, u), y + sin(u * PI) * 9.0))
		_rope(c, pts, float(k), rope_w[k], 6.0)
	# corner posts (left = red corner, right = blue corner)
	for sgn in [0, 1]:
		var px := 150.0 if sgn == 0 else 1130.0
		var post := PackedVector2Array([Vector2(px - 15, 262), Vector2(px + 15, 262), Vector2(px + 19, 520), Vector2(px - 19, 520)])
		Pencil.wash = Pencil.W_METAL
		Pencil.part(c, post, 0.42, 0.7, 0.3 + sgn, Vector2(px, 390), Vector2(0, 1), Vector2(-0.8, 0), 9.0, 2.6)
		Pencil.wash = Pencil.W_NONE
		c.draw_line(Vector2(px - 8, 268), Vector2(px - 10, 515), Color(1, 1, 1, 0.35), 3.0, true)
		# corner pad wrapping the turnbuckles
		var pad := Pencil.smooth(PackedVector2Array([Vector2(px - 30, 352), Vector2(px + 30, 352), Vector2(px + 32, 470), Vector2(px - 32, 470)]), 3, true)
		Pencil.wash = Pencil.W_ROPE_RED if sgn == 0 else Pencil.W_ROPE_BLUE
		Pencil.part(c, pad, 0.30, 0.7, 0.6 + sgn * 0.1, Vector2(px, 410), ax, Vector2(-0.7, -0.6), 6.0, 2.4)
		Pencil.wash = Pencil.W_NONE
		for k in 3:
			c.draw_line(Vector2(px - 28, float(yl[k]) + 18.0), Vector2(px + 28, float(yl[k]) + 18.0), Color(0.08, 0.08, 0.1, 0.35), 1.5, true)
		Pencil.wash = Pencil.W_METAL
		Pencil.part(c, Pencil.ellipse(Vector2(px, 262), 20, 9, 0.0, 12), 0.3, 0.6, 0.9, Vector2(px, 262), ax, Vector2(-0.6, -0.6), 5.0, 2.2)
		Pencil.wash = Pencil.W_NONE
		# side ropes running toward the viewer
		for k in 3:
			var sx := 1.0 if sgn == 0 else -1.0
			var start := Vector2(px, float(yl[k]))
			var end := Vector2(px - sx * 260.0 - sx * 80.0 * float(k), 560.0 + 70.0 * float(k))
			var pts2 := PackedVector2Array()
			for i in 9:
				var u := float(i) / 8.0
				pts2.append(start.lerp(end, u) + Vector2(0, sin(u * PI) * 6.0))
			_rope(c, pts2, float(k) + 5.0 * float(sgn), rope_w[k], 7.0)

func _rope(c: CanvasItem, pts: PackedVector2Array, sd: float, w: int, half: float) -> void:
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	for i in pts.size():
		top.append(pts[i] + Vector2(0, -half))
		bot.append(pts[i] + Vector2(0, half))
	var poly := top.duplicate()
	for i in range(bot.size() - 1, -1, -1):
		poly.append(bot[i])
	# cast shadow on whatever is behind
	c.draw_polyline(Pencil.translate_poly(pts, Vector2(0, half + 5.0)), Color(0.05, 0.05, 0.1, 0.22), half * 1.2, true)
	Pencil.wash = w
	Pencil.part(c, poly, 0.22, 0.75, 0.2 + sd * 0.1, pts[0], (pts[pts.size() - 1] - pts[0]).normalized(), Vector2(0, -1), 5.0, 2.2)
	Pencil.wash = Pencil.W_NONE
	# specular line along the top and twisted-rope ticks
	c.draw_polyline(Pencil.translate_poly(pts, Vector2(0, -half * 0.45)), Color(1, 1, 1, 0.55), 1.8, true)
	for i in range(1, pts.size() - 1, 1):
		var p := pts[i]
		Pencil.stroke(c, p + Vector2(-4, -half), p + Vector2(4, half), 1.0, sd + float(i), 0.3, 0.4)
