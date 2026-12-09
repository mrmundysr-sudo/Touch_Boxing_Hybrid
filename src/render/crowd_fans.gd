extends Node2D
## A handful of fans whose raised fists get livelier with crowd energy. Drawn as hazy silhouettes with a rim
## of ring light so they sit inside the baked crowd instead of on top of it.
var t: float = 0.0
var energy: float = 0.0
const SPOTS := [Vector2(40, 330), Vector2(200, 300), Vector2(330, 250), Vector2(560, 262), Vector2(760, 255), Vector2(930, 300), Vector2(1090, 258), Vector2(1240, 330), Vector2(-120, 300), Vector2(1380, 300)]
const SLEEVES := [Color(0.42, 0.24, 0.24), Color(0.24, 0.30, 0.46), Color(0.46, 0.38, 0.22), Color(0.30, 0.30, 0.34)]
func _process(_dt: float) -> void:
	queue_redraw()
func _draw() -> void:
	var amp := 0.25 + 0.75 * energy
	var ink := Color(0.07, 0.07, 0.1, 0.9)
	for i in SPOTS.size():
		var base: Vector2 = SPOTS[i]
		var ph := t * (3.0 + 2.5 * energy) + float(i) * 2.3
		var tip := base + Vector2(sin(ph) * 16.0 * amp, -70.0 - 20.0 * amp - cos(ph * 1.3) * 8.0)
		var arm := Pencil.smooth(PackedVector2Array([base, base.lerp(tip, 0.5) + Vector2(5, 0), tip]), 3, false)
		var sleeve: Color = SLEEVES[i % SLEEVES.size()]
		draw_polyline(arm, ink, 21.0, true)
		draw_polyline(arm, sleeve, 16.0, true)
		var rim := 1.0 if base.x < 640.0 else -1.0
		draw_polyline(Pencil.translate_poly(arm, Vector2(rim * 6.0, 0)), Color(1.0, 0.9, 0.72, 0.35), 2.5, true)
		draw_circle(tip, 17.0, ink)
		draw_circle(tip, 14.0, Color(0.62, 0.47, 0.40))
		draw_circle(tip + Vector2(-4, -4), 6.5, Color(0.74, 0.58, 0.48))
		draw_arc(tip, 15.0, -PI * 0.5 - rim * 0.9, -PI * 0.5 + rim * 0.4, 8, Color(1.0, 0.92, 0.75, 0.5), 2.0, true)
