extends Node2D
## Animated lamp bloom + crowd camera flashes over the baked backdrop (cheap: translucent discs).
var t: float = 0.0
var energy: float = 0.0
const LAMPS := [140.0, 400.0, 640.0, 880.0, 1140.0]
func _process(_dt: float) -> void:
	queue_redraw()
func _draw() -> void:
	for i in LAMPS.size():
		var lx: float = LAMPS[i]
		var pulse := 0.5 + 0.5 * sin(t * (1.3 + 0.2 * float(i)) + float(i) * 1.7)
		var a := 0.10 + 0.04 * pulse + 0.10 * energy
		for k in 5:
			var r := 10.0 + 16.0 * float(k) + energy * 5.0 * float(k)
			draw_circle(Vector2(lx, 58), r, Color(1.0, 0.97, 0.86, a * (1.0 - 0.18 * float(k))))
		draw_circle(Vector2(lx, 58), 9.0, Color(1.0, 1.0, 0.96, 0.9))
	# camera flashes in the crowd: a few always, a storm when the crowd erupts
	var slots := 4 + int(energy * 18.0)
	var frame := int(t * 9.0)
	for s in slots:
		var h := Pencil.hash01(float(frame) * 0.731 + float(s) * 3.17)
		if h < 0.80 - energy * 0.35:
			continue
		var px := -300.0 + 1880.0 * Pencil.hash01(float(frame) * 1.37 + float(s) * 7.1)
		var py := 200.0 + 230.0 * Pencil.hash01(float(frame) * 2.11 + float(s) * 5.3)
		var k := 0.6 + 0.4 * h
		draw_circle(Vector2(px, py), 18.0 * k, Color(1.0, 1.0, 0.95, 0.12))
		draw_circle(Vector2(px, py), 7.0 * k, Color(1.0, 1.0, 0.97, 0.55))
		draw_circle(Vector2(px, py), 3.0 * k, Color(1, 1, 1, 0.95))
		draw_line(Vector2(px - 14.0 * k, py), Vector2(px + 14.0 * k, py), Color(1, 1, 1, 0.5), 1.2, true)
		draw_line(Vector2(px, py - 10.0 * k), Vector2(px, py + 10.0 * k), Color(1, 1, 1, 0.5), 1.2, true)
