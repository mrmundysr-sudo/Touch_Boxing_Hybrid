class_name HudArt
extends RefCounted
## Illustrated HUD skin (used when GameSettings.art_style == "illustrated"). Same layout and hit areas as the
## pencil HUD, restyled to the approved art: painted expression portraits chosen from live fight state,
## bronze-framed meters, comic-art banners from the effects sheet, display fonts (Bangers / Oswald, OFL).

static var _display: Font
static var _ui: FontVariation
static var _ui_bold: FontVariation

const CREAM := Color(0.98, 0.94, 0.84)
const INK := Color(0.10, 0.07, 0.05)
const BRONZE := Color(0.80, 0.60, 0.30)
const BRONZE_D := Color(0.42, 0.28, 0.12)
const RED := Color(0.80, 0.16, 0.10)

static func display() -> Font:
	if _display == null:
		_display = load("res://assets/fonts/Bangers-Regular.ttf")
	return _display

static func ui(bold: bool = false) -> Font:
	if _ui == null:
		var base: FontFile = load("res://assets/fonts/Oswald.ttf")
		_ui = FontVariation.new()
		_ui.base_font = base
		_ui.variation_opentype = {"wght": 500}
		_ui_bold = FontVariation.new()
		_ui_bold.base_font = base
		_ui_bold.variation_opentype = {"wght": 700}
	return _ui_bold if bold else _ui

static func text(c: CanvasItem, s: String, pos: Vector2, size: int, col: Color, font: Font, outline: Color = INK, opx: int = 6,
		align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, shadow: Color = Color(0, 0, 0, 0)) -> void:
	if shadow.a > 0.0:
		c.draw_string_outline(font, pos + Vector2(3, 4), s, align, width, size, opx, shadow)
	if outline.a > 0.0 and opx > 0:
		c.draw_string_outline(font, pos, s, align, width, size, opx, outline)
	c.draw_string(font, pos, s, align, width, size, col)

static func box(c: CanvasItem, r: Rect2, bg: Color, border: Color = BRONZE, bw: int = 3, radius: int = 10, shadow: bool = true) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(2, 4)
	c.draw_style_box(sb, r)

static func ramp(x: float) -> Color:
	var red := Color(0.86, 0.18, 0.10)
	var yel := Color(0.96, 0.74, 0.16)
	var grn := Color(0.36, 0.74, 0.22)
	if x < 0.3:
		return red
	if x < 0.55:
		return red.lerp(yel, (x - 0.3) / 0.25)
	if x < 0.75:
		return yel.lerp(grn, (x - 0.55) / 0.2)
	return grn

## Meter: dark recess, bronze rim, coloured fill with a glossy highlight, damage trail and 10% ticks.
static func meter(c: CanvasItem, r: Rect2, v: float, trail: float, flip: bool, col: Color, flash: float, ticks: bool) -> void:
	box(c, r.grow(3.0), Color(0.08, 0.05, 0.04, 0.92), BRONZE, 2, int(r.size.y * 0.5) + 2)
	var inner := r
	var fw := inner.size.x * clampf(v, 0.0, 1.0)
	var tw := inner.size.x * clampf(trail, 0.0, 1.0)
	if tw > fw + 0.5:
		var tr := Rect2(inner.position.x + (inner.size.x - tw if flip else fw), inner.position.y, tw - fw, inner.size.y)
		box(c, tr, Color(0.98, 0.86, 0.62, 0.9), Color(0, 0, 0, 0), 0, int(r.size.y * 0.5), false)
	if fw > 1.0:
		var fr := Rect2(inner.position.x + (inner.size.x - fw if flip else 0.0), inner.position.y, fw, inner.size.y)
		box(c, fr, col.darkened(0.15), Color(0, 0, 0, 0), 0, int(r.size.y * 0.5), false)
		var gl := Rect2(fr.position + Vector2(4, 2), Vector2(maxf(fr.size.x - 8.0, 0.0), fr.size.y * 0.36))
		box(c, gl, Color(1, 1, 1, 0.30), Color(0, 0, 0, 0), 0, int(gl.size.y * 0.5), false)
		var lo := Rect2(fr.position + Vector2(2, fr.size.y * 0.62), Vector2(maxf(fr.size.x - 4.0, 0.0), fr.size.y * 0.34))
		box(c, lo, Color(0, 0, 0, 0.16), Color(0, 0, 0, 0), 0, int(lo.size.y * 0.5), false)
	if ticks:
		for k in range(1, 10):
			var tx := inner.position.x + inner.size.x * float(k) / 10.0
			c.draw_line(Vector2(tx, inner.position.y + inner.size.y * 0.6), Vector2(tx, inner.end.y - 1.0), Color(0, 0, 0, 0.35), 2.0)
	if flash > 0.0:
		box(c, r, Color(1, 1, 1, 0.55 * flash), Color(0, 0, 0, 0), 0, int(r.size.y * 0.5), false)

## Portrait expression from live state (event driven): attacked -> surprised, attacking -> angry/focused,
## worn -> injured/hurt, tired -> exhausted, staggered -> stunned.
static func portrait_expr(fid: int, f: Fighter, v: CharacterView, flash: float) -> String:
	var A := Fighter.Act
	var cond := v.cond
	if fid == 0:
		if f.act in [A.DOWN, A.GETUP, A.STAGGER, A.STUN, A.LOSE]:
			return "exhausted" if f.act != A.STUN else "surprised"
		if flash > 0.45:
			return "surprised"
		if cond.wear > 0.55:
			return "injured"
		if cond.fatigue > 0.6:
			return "exhausted"
		if f.act == A.PUNCH or f.act == A.BLOCK:
			return "focused"
		return "confident"
	if f.act in [A.DOWN, A.GETUP, A.STAGGER, A.STUN]:
		return "stunned"
	if flash > 0.45:
		return "hurt" if (GameSettings.blood_full and cond.wear > 0.3) else "stunned"
	if f.act == A.PUNCH or f.act == A.WIN:
		return "angry"
	if cond.wear > 0.55:
		return "hurt" if GameSettings.blood_full else "focused"
	if f.act == A.BLOCK or cond.wear > 0.3:
		return "focused"
	return "confident"

static func portrait(c: CanvasItem, rect: Rect2, fid: int, expr: String, flash: float, t: float) -> void:
	var accent := Color(0.18, 0.30, 0.58) if fid == 0 else Color(0.58, 0.12, 0.10)
	box(c, rect.grow(4.0), Color(0.07, 0.05, 0.04), BRONZE, 3, 12)
	var inner := rect
	var sb := StyleBoxFlat.new()
	sb.bg_color = accent.darkened(0.35)
	sb.set_corner_radius_all(9)
	c.draw_style_box(sb, inner)
	for k in 5:
		c.draw_circle(inner.get_center() + Vector2(0, -8), inner.size.x * (0.46 - 0.07 * float(k)), Color(1.0, 0.85, 0.55, 0.06))
	var tex := HybridAssets.portrait("kid" if fid == 0 else "bruno", expr)
	if tex != null:
		var s := inner.size.x / float(tex.get_width()) * 1.08
		var drawn := Vector2(tex.get_width(), tex.get_height()) * s
		var pos := Vector2(inner.get_center().x - drawn.x * 0.5, inner.end.y - drawn.y + 4.0)
		var shake := Vector2(sin(t * 60.0), cos(t * 53.0)) * 3.0 * flash
		c.draw_set_transform(pos + shake, 0.0, Vector2(s, s))
		# keep the head inside the card: draw clipped by region
		var src := Rect2(Vector2.ZERO, Vector2(tex.get_width(), minf(float(tex.get_height()), (inner.end.y - pos.y) / s)))
		c.draw_texture_rect_region(tex, Rect2(Vector2.ZERO, src.size), src, Color(1, 1 - 0.4 * flash, 1 - 0.45 * flash))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# bronze inner rim over the image edge
	var rim := StyleBoxFlat.new()
	rim.draw_center = false
	rim.border_color = BRONZE_D
	rim.set_border_width_all(2)
	rim.set_corner_radius_all(9)
	c.draw_style_box(rim, inner)

static func knock_pip(c: CanvasItem, p: Vector2) -> void:
	c.draw_circle(p, 9.0, BRONZE_D)
	c.draw_circle(p, 7.0, RED)
	c.draw_circle(p + Vector2(-2, -2), 2.5, Color(1, 0.8, 0.7, 0.8))

## Banner: art from the effects sheet where it exists, otherwise display type in the same style.
static func banner(c: CanvasItem, main: String, center: Vector2, pop: float, a: float) -> void:
	var key := ""
	match main:
		"FIGHT!": key = "txt_fight"
		"K.O.!": key = "txt_knockout"
		"ROUND 1": key = "txt_round"
	var tex := HybridAssets.fx_tex(key) if key != "" else null
	if tex != null:
		var s := pop * (1.15 if key == "txt_knockout" else 1.0)
		c.draw_set_transform(center, -0.04, Vector2(s, s))
		c.draw_texture(tex, -Vector2(tex.get_width(), tex.get_height()) * 0.5, Color(1, 1, 1, a))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var col := Color(0.98, 0.80, 0.22, a) if not main.begins_with("ROUND") else Color(CREAM.r, CREAM.g, CREAM.b, a)
	if main == "KNOCKDOWN!" or main == "TIME!":
		col = Color(0.95, 0.25, 0.14, a)
	c.draw_set_transform(center, -0.05, Vector2(pop, pop))
	text(c, main, Vector2(-460, 40), 118, col, display(), Color(INK.r, INK.g, INK.b, a), 14, HORIZONTAL_ALIGNMENT_CENTER, 920.0, Color(0.55, 0.08, 0.04, a * 0.9))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func button(c: CanvasItem, r: Rect2, label: String, size: int, base: Color, pulse: float = 1.0) -> void:
	c.draw_set_transform(r.get_center(), 0.0, Vector2(pulse, pulse))
	var lr := Rect2(-r.size * 0.5, r.size)
	box(c, lr, base, BRONZE, 4, 16)
	var hl := Rect2(lr.position + Vector2(8, 6), Vector2(lr.size.x - 16, lr.size.y * 0.35))
	box(c, hl, Color(1, 1, 1, 0.14), Color(0, 0, 0, 0), 0, 10, false)
	text(c, label, Vector2(lr.position.x, lr.position.y + lr.size.y * 0.5 + float(size) * 0.36), size, CREAM, display(), INK, 8, HORIZONTAL_ALIGNMENT_CENTER, lr.size.x)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func toggle(c: CanvasItem, r: Rect2, on: bool, on_text: String, off_text: String) -> void:
	box(c, r, Color(0.24, 0.50, 0.20) if on else Color(0.30, 0.22, 0.16), BRONZE, 3, 12, false)
	text(c, on_text if on else off_text, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + 9.0), 26, CREAM, ui(true), INK, 4, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
