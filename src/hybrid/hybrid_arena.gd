class_name HybridArena
extends Node2D
## Illustrated arena (drop-in for EnvironmentRenderer: build(), cheer(), crowd_energy).
## Layers, back to front:
##   1. painted backdrop through arena_crowd.gdshader  (living crowd, pushed back in value)
##   2. atmosphere: lamp bloom, drifting dust in the light shafts, camera flashes in the stands
##   3. ring overlay cut from the same painting (ropes, posts, canvas) so the crowd moves BEHIND the ropes
##   4. contact shadows + spotlight pool on the canvas under the fighters
## The painting is cover-fitted to whatever the visible area is (16:9 .. 21:9 phones, 4:3 tablets) with a
## little overscan for camera shake / push-in.

const STAGE := Vector2(1280.0, 720.0)
var crowd_energy: float = 0.0
var _t: float = 0.0
var _bg: Sprite2D
var _ring: Sprite2D
var _atmo: _Atmo
var _floor: _Floor
var _mat: ShaderMaterial
var _scale: float = 1.0
var _origin := Vector2.ZERO
var _flash: float = 0.0

class _Atmo extends Node2D:
	var host: HybridArena
	var motes: Array = []
	func _ready() -> void:
		var cm := CanvasItemMaterial.new()
		cm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = cm
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		for i in 70:
			motes.append({"lamp": rng.randi() % 3, "u": rng.randf(), "v": rng.randf() * 2.0 - 1.0, "sp": rng.randf_range(0.02, 0.06), "r": rng.randf_range(1.0, 2.6), "ph": rng.randf() * TAU})
	func _draw() -> void:
		host._draw_atmo(self)

class _Floor extends Node2D:
	var host: HybridArena
	func _draw() -> void:
		host._draw_floor(self)

func build() -> void:
	var a := HybridAssets.arena()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/arena_crowd.gdshader")
	_mat.set_shader_parameter("crowd_mask", HybridAssets.tex(a.crowd_mask))
	_bg = Sprite2D.new()
	_bg.texture = HybridAssets.tex(a.bg)
	_bg.centered = false
	_bg.material = _mat
	add_child(_bg)
	_atmo = _Atmo.new()
	_atmo.host = self
	add_child(_atmo)
	_ring = Sprite2D.new()
	_ring.texture = HybridAssets.tex(a.ring)
	_ring.centered = false
	add_child(_ring)
	_floor = _Floor.new()
	_floor.host = self
	add_child(_floor)
	_layout()

func cheer(amount: float) -> void:
	crowd_energy = clampf(crowd_energy + amount, 0.0, 1.0)
	_flash = maxf(_flash, amount * 0.6)

func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size if is_inside_tree() else STAGE
	var a := HybridAssets.arena()
	var isz := Vector2(a.size[0], a.size[1])
	_scale = maxf(vs.x / isz.x, vs.y / isz.y) * 1.07
	# centre horizontally on the stage; vertically keep the canvas line near the same stage height
	var drawn := isz * _scale
	_origin = Vector2(STAGE.x * 0.5 - drawn.x * 0.5, STAGE.y * 0.5 - drawn.y * 0.52)
	for sp in [_bg, _ring]:
		sp.position = _origin
		sp.scale = Vector2.ONE * _scale

func img_to_stage(p: Vector2) -> Vector2:
	return _origin + p * _scale

func _process(dt: float) -> void:
	_t += dt
	crowd_energy = move_toward(crowd_energy, 0.0, dt * 0.30)
	_flash = move_toward(_flash, 0.0, dt * 1.5)
	_mat.set_shader_parameter("t", _t)
	_mat.set_shader_parameter("energy", crowd_energy)
	_mat.set_shader_parameter("flash", _flash)
	_layout()
	_atmo.queue_redraw()
	_floor.queue_redraw()

func _draw_atmo(c: CanvasItem) -> void:
	var a := HybridAssets.arena()
	var lamps: Array = a.lamps
	# lamp bloom (additive), gentle flicker; brighter when the crowd erupts
	for i in lamps.size():
		var lp := img_to_stage(Vector2(lamps[i][0], lamps[i][1]))
		var big := i < 3
		var fl := 0.85 + 0.15 * sin(_t * (11.0 + float(i) * 1.7)) * sin(_t * 3.1 + float(i))
		var base := (0.10 if big else 0.06) * fl * (1.0 + crowd_energy * 0.8)
		for k in 5:
			var r := (14.0 + 20.0 * float(k)) * _scale * (1.6 if big else 1.0)
			c.draw_circle(lp + Vector2(0, 6.0 * _scale), r, Color(1.0, 0.86, 0.6, base * (1.0 - 0.17 * float(k))))
	# dust drifting through the three big light shafts
	for m in _atmo.motes:
		var lamp: Array = lamps[int(m.lamp)]
		var top := img_to_stage(Vector2(lamp[0], lamp[1] + 30.0))
		var u: float = fmod(float(m.u) + _t * float(m.sp), 1.0)
		var spread := 0.18 + 0.55 * u
		var p := top + Vector2(float(m.v) * spread * 220.0 * _scale + sin(_t * 0.7 + float(m.ph)) * 6.0, u * 520.0 * _scale)
		var al := sin(u * PI) * (0.20 + 0.15 * sin(_t * 2.0 + float(m.ph)))
		c.draw_circle(p, float(m.r) * _scale, Color(1.0, 0.92, 0.75, al))
	# camera flashes in the stands
	var slots := 3 + int(crowd_energy * 16.0)
	var frame := int(_t * 9.0)
	for s in slots:
		var h := Pencil.hash01(float(frame) * 0.731 + float(s) * 3.17)
		if h < 0.84 - crowd_energy * 0.4:
			continue
		var p := img_to_stage(Vector2(80.0 + 1440.0 * Pencil.hash01(float(frame) * 1.37 + float(s) * 7.1), 230.0 + 270.0 * Pencil.hash01(float(frame) * 2.11 + float(s) * 5.3)))
		var k := (0.6 + 0.4 * h) * _scale
		c.draw_circle(p, 20.0 * k, Color(1.0, 0.98, 0.9, 0.10))
		c.draw_circle(p, 7.0 * k, Color(1.0, 1.0, 0.95, 0.45))
		c.draw_circle(p, 2.5 * k, Color(1, 1, 1, 0.9))
		c.draw_line(p - Vector2(15, 0) * k, p + Vector2(15, 0) * k, Color(1, 1, 1, 0.35), 1.2, true)
		c.draw_line(p - Vector2(0, 11) * k, p + Vector2(0, 11) * k, Color(1, 1, 1, 0.35), 1.2, true)

func _draw_floor(c: CanvasItem) -> void:
	# warm spotlight pool on the canvas + soft contact shadows under both fighters (grounding)
	var cy := HybridArena._pool_y()
	_ellipse_grad(c, Vector2(700, cy + 40.0), Vector2(520, 70), Color(1.0, 0.9, 0.7, 0.12), Color(1.0, 0.9, 0.7, 0.0))
	_ellipse_grad(c, Vector2(830, 712), Vector2(250, 40), Color(0.05, 0.03, 0.02, 0.45), Color(0.05, 0.03, 0.02, 0.0))
	_ellipse_grad(c, Vector2(390, 740), Vector2(220, 36), Color(0.05, 0.03, 0.02, 0.35), Color(0.05, 0.03, 0.02, 0.0))

static func _pool_y() -> float:
	return 560.0

static func _ellipse_grad(c: CanvasItem, ctr: Vector2, r: Vector2, inner: Color, outer: Color) -> void:
	var n := 28
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		c.draw_polygon(PackedVector2Array([ctr, ctr + Vector2(cos(a0) * r.x, sin(a0) * r.y), ctr + Vector2(cos(a1) * r.x, sin(a1) * r.y)]), PackedColorArray([inner, outer, outer]))
