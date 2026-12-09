class_name Pencil
extends RefCounted
## Procedural graphite-pencil drawing toolkit. Every function draws onto a CanvasItem inside its _draw().
## Fills go through shaders/pencil.gdshader (hatching is generated on the GPU in each part's own
## coordinate frame, so strokes travel with limbs). Outlines are jittered polylines that "boil" ~10x/s.

const PAPER := Color(0.945, 0.915, 0.86)
const GRAPHITE := Color(0.12, 0.12, 0.14)
const RED := Color(0.72, 0.16, 0.14)

# Watercolour wash palette (indices into PAL[] in shaders/pencil.gdshader). Set Pencil.wash before drawing
# opaque fills; 0 = bare paper. Overlays (alpha < 1) ignore it.
const W_NONE := 0
const W_SKIN_KID := 1
const W_SKIN_BRUNO := 2
const W_BLUE := 3
const W_CRIMSON := 4
const W_GLOVE_RED := 5
const W_GLOVE_BLACK := 6
const W_CANVAS := 7
const W_ROPE_RED := 8
const W_ROPE_BLUE := 9
const W_ROPE_WHITE := 10
const W_GOLD := 11
const W_ARENA := 12
const W_CROWD := 13
const W_HAIR := 14
const W_METAL := 15
static var wash: int = 0

static var boil_frame: int = 0
static var _mat: ShaderMaterial

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/pencil.gdshader")
	return _mat

static func set_time(t: float) -> void:
	var f := int(t * 10.0)
	if f != boil_frame:
		boil_frame = f
		material().set_shader_parameter("boil", float(f))

# ------------------------------------------------------------------ noise / geometry helpers

static func hash01(a: float) -> float:
	var h := sin(a * 12.9898) * 43758.5453
	return h - floorf(h)

static func jit(i: int, seed_v: float, amp: float) -> Vector2:
	var f := float(boil_frame)
	var h := sin(float(i) * 12.9898 + seed_v * 78.233 + f * 37.719) * 43758.5453
	var h2 := sin(float(i) * 39.346 + seed_v * 11.135 + f * 17.123) * 24634.6345
	return Vector2(h - floorf(h) - 0.5, h2 - floorf(h2) - 0.5) * (2.0 * amp)

static func smooth(ctrl: PackedVector2Array, sub: int = 4, closed: bool = true) -> PackedVector2Array:
	var n := ctrl.size()
	var out := PackedVector2Array()
	if n < 3:
		return ctrl
	var segs := n if closed else n - 1
	for i in segs:
		var p0 := ctrl[(i - 1 + n) % n] if (closed or i > 0) else ctrl[0]
		var p1 := ctrl[i]
		var p2 := ctrl[(i + 1) % n]
		var p3 := ctrl[(i + 2) % n] if (closed or i + 2 < n) else ctrl[n - 1]
		for s in sub:
			var t := float(s) / float(sub)
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	if not closed:
		out.append(ctrl[n - 1])
	return out

static func ellipse(c: Vector2, rx: float, ry: float, rot: float = 0.0, n: int = 16) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	var cs := cos(rot)
	var sn := sin(rot)
	for i in n:
		var a := TAU * float(i) / float(n)
		var p := Vector2(cos(a) * rx, sin(a) * ry)
		out[i] = c + Vector2(p.x * cs - p.y * sn, p.x * sn + p.y * cs)
	return out

## Tapered limb silhouette between two joints (convex hull of two discs: always a valid simple polygon).
static func capsule(a: Vector2, b: Vector2, ra: float, rb: float, cap: int = 6) -> PackedVector2Array:
	var d := b - a
	var dist := d.length()
	if dist < absf(ra - rb) + 1.0:
		return ellipse(a if ra > rb else b, maxf(ra, rb), maxf(ra, rb), 0.0, 12)
	var ang := d.angle()
	# tangent offset angle for unequal radii
	var k := acos(clampf((ra - rb) / dist, -1.0, 1.0))
	var pts := PackedVector2Array()
	for i in cap + 1:                         # cap around b (from +k to -k through direction d)
		var t := lerpf(ang - k, ang + k, float(i) / float(cap))
		pts.append(b + Vector2(cos(t), sin(t)) * rb)
	for i in cap + 1:                         # cap around a
		var t := lerpf(ang + k, ang + TAU - k, float(i) / float(cap))
		pts.append(a + Vector2(cos(t), sin(t)) * ra)
	return pts

## Variable-radius tube along a path (muscular limbs). `radius_at(u)` is evaluated for u in 0..1 along the path.
static func tube(path: PackedVector2Array, radius_at: Callable) -> PackedVector2Array:
	var n := path.size()
	var lens: Array[float] = [0.0]
	for i in range(1, n):
		lens.append(lens[i - 1] + path[i].distance_to(path[i - 1]))
	var total: float = maxf(lens[n - 1], 0.001)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in n:
		var t := (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)])
		var nn := Vector2(-t.y, t.x).normalized()
		var r: float = radius_at.call(lens[i] / total)
		left.append(path[i] + nn * r)
		right.append(path[i] - nn * r)
	right.reverse()
	return left + right

static func translate_poly(p: PackedVector2Array, off: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(p.size())
	for i in p.size():
		out[i] = p[i] + off
	return out

static func transform_poly(p: PackedVector2Array, xf: Transform2D) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(p.size())
	for i in p.size():
		out[i] = xf * p[i]
	return out

# ------------------------------------------------------------------ drawing primitives

## Blue channel packing: legacy red-pencil amount, or the current wash index for opaque fills.
static func _bchan(tint: float, opaque: bool) -> float:
	if opaque and wash > 0:
		return 0.5 + (float(wash) + 0.5) / 32.0
	return clampf(tint, 0.0, 1.0) * 0.49

## Run `body` with `w` as the active wash, restoring the previous one afterwards.
static func with_wash(w: int, body: Callable) -> void:
	var prev := wash
	wash = w
	body.call()
	wash = prev

## Fill a polygon with shader-generated hatching. tone: 0 bare paper .. 1 dense graphite.
## origin/axis define the part's own frame so hatching moves with the limb.
## opaque=false draws an ink-only overlay (bruises, shadow crescents) with alpha.
static func fill(ci: CanvasItem, pts: PackedVector2Array, tone: float, seed_v: float, origin: Vector2, axis: Vector2,
		opaque: bool = true, alpha: float = 1.0, tint: float = 0.0) -> void:
	var n := pts.size()
	if n < 3 or Geometry2D.triangulate_polygon(pts).is_empty():
		return                        # degenerate / self-intersecting: skip rather than spam engine errors
	var uvs := PackedVector2Array()
	uvs.resize(n)
	var ay := Vector2(-axis.y, axis.x)
	for i in n:
		var d := pts[i] - origin
		uvs[i] = Vector2(100.0 + d.dot(axis) * 0.01, d.dot(ay) * 0.01)
	var col := Color(clampf(tone, 0.0, 1.0), fposmod(seed_v, 1.0), _bchan(tint, opaque), 1.0 if opaque else clampf(alpha, 0.02, 0.98))
	ci.draw_colored_polygon(pts, col, uvs)


## Outward unit normals of a closed polygon's vertices (smooth, averaged from both edges).
static func vertex_normals(pts: PackedVector2Array) -> PackedVector2Array:
	var n := pts.size()
	var out := PackedVector2Array()
	out.resize(n)
	var area := 0.0
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	var sgn := 1.0 if area > 0.0 else -1.0
	for i in n:
		var d := pts[(i + 1) % n] - pts[(i - 1 + n) % n]
		var nn := Vector2(d.y, -d.x) * sgn
		out[i] = nn.normalized() if nn.length() > 0.0001 else Vector2.UP
	return out

## 0 (fully lit) .. 1 (core shadow) for a surface normal.
static func shadow_of(nrm: Vector2, light: Vector2) -> float:
	var s := nrm.dot(light.normalized())          # +1 facing the light
	return pow(clampf(0.5 - 0.62 * s, 0.0, 1.0), 1.25)

## Form-shaded fill: the tone varies smoothly from lit side to shadow side, so the GPU hatching thickens into
## cross-hatching exactly where the surface turns away from the light (like a real pencil rendering).
static func form_fill(ci: CanvasItem, pts: PackedVector2Array, tone: float, shade: float, seed_v: float, origin: Vector2, axis: Vector2,
		light: Vector2, tint: float = 0.0) -> void:
	var n := pts.size()
	if n < 3 or Geometry2D.triangulate_polygon(pts).is_empty():
		return
	var nrm := vertex_normals(pts)
	var uvs := PackedVector2Array()
	uvs.resize(n)
	var cols := PackedColorArray()
	cols.resize(n)
	var ay := Vector2(-axis.y, axis.x)
	var g := fposmod(seed_v, 1.0)
	var bc := _bchan(tint, true)
	for i in n:
		var d := pts[i] - origin
		uvs[i] = Vector2(100.0 + d.dot(axis) * 0.01, d.dot(ay) * 0.01)
		var sh := shadow_of(nrm[i], light)
		cols[i] = Color(clampf(tone * (0.30 + 0.70 * sh) + shade * 1.25 * sh * sh, 0.0, 1.0), g, bc, 1.0)
	ci.draw_polygon(pts, cols, uvs)

## Contour line with weight that swells on the shadow side and thins toward the light (three width buckets
## = three draw calls). Double-stroked and jittered so it still "boils".
static func contour(ci: CanvasItem, pts: PackedVector2Array, w: float, seed_v: float, light: Vector2, amp: float = 1.0,
		col: Color = GRAPHITE, closed: bool = true) -> void:
	var n := pts.size()
	if n < 2:
		return
	var nrm := vertex_normals(pts)
	var j := PackedVector2Array()
	j.resize(n)
	for i in n:
		j[i] = pts[i] + jit(i, seed_v, amp)
	var widths := [w * 0.55, w * 0.95, w * 1.55]
	var segs := n if closed else n - 1
	var run := PackedVector2Array()
	var cur := -1
	for i in segs:
		var sh := shadow_of(nrm[i], light)
		var bk: int = 0 if sh < 0.30 else (1 if sh < 0.62 else 2)
		if bk != cur:
			if run.size() >= 2:
				ci.draw_polyline(run, col, widths[cur], true)
			run = PackedVector2Array([j[i]])
			cur = bk
		run.append(j[(i + 1) % n])
	if run.size() >= 2:
		ci.draw_polyline(run, col, widths[cur], true)
	# faint second pass: loose, offset, thin (hand-drawn re-stroke). Polyline, not multiline: CanvasGroup drops multilines.
	var loose := PackedVector2Array()
	loose.resize(n + (1 if closed else 0))
	for i in n:
		loose[i] = pts[i] + jit(i + 101, seed_v + 3.7, amp * 0.9)
	if closed:
		loose[n] = loose[0]
	ci.draw_polyline(loose, Color(col.r, col.g, col.b, col.a * 0.38), w * 0.45, true)

## Soft pencil shadow: ink-only fan, alpha fading from `center_alpha` to 0 at the rim (no hard edge).
static func soft_shadow(ci: CanvasItem, c: Vector2, rx: float, ry: float, rot: float, center_alpha: float, tone: float, seed_v: float, origin: Vector2, axis: Vector2) -> void:
	var rim := ellipse(c, rx, ry, rot, 14)
	var ay := Vector2(-axis.y, axis.x)
	var g := fposmod(seed_v, 1.0)
	var uv_c := Vector2(100.0 + (c - origin).dot(axis) * 0.01, (c - origin).dot(ay) * 0.01)
	for i in 14:
		var a := rim[i]
		var b := rim[(i + 1) % 14]
		var tri := PackedVector2Array([c, a, b])
		var cols := PackedColorArray([Color(tone, g, 0.0, center_alpha), Color(tone, g, 0.0, 0.02), Color(tone, g, 0.0, 0.02)])
		var uvs := PackedVector2Array([uv_c, Vector2(100.0 + (a - origin).dot(axis) * 0.01, (a - origin).dot(ay) * 0.01), Vector2(100.0 + (b - origin).dot(axis) * 0.01, (b - origin).dot(ay) * 0.01)])
		ci.draw_polygon(tri, cols, uvs)

static func outline(ci: CanvasItem, pts: PackedVector2Array, w: float = 2.4, seed_v: float = 0.0, amp: float = 1.1,
		col: Color = GRAPHITE, closed: bool = true, double: bool = true) -> void:
	var n := pts.size()
	if n < 2:
		return
	var a := PackedVector2Array()
	a.resize(n + (1 if closed else 0))
	for i in n:
		a[i] = pts[i] + jit(i, seed_v, amp)
	if closed:
		a[n] = a[0]
	ci.draw_polyline(a, col, w, true)
	if double:
		var b := PackedVector2Array()
		b.resize(a.size())
		for i in n:
			b[i] = pts[i] + jit(i + 101, seed_v + 3.7, amp * 1.5)
		if closed:
			b[n] = b[0]
		ci.draw_polyline(b, Color(col.r, col.g, col.b, col.a * 0.5), w * 0.55, true)

## Complete shaded body part: base hatch, a shadow crescent on the side away from the light, outline.
static var light: Vector2 = Vector2(-0.55, -0.83)      # toward the key light (up-left)

static func part(ci: CanvasItem, pts: PackedVector2Array, tone: float, shade: float, seed_v: float, origin: Vector2, axis: Vector2,
		light_dir: Vector2 = Vector2(-0.7, -0.7), shade_off: float = 14.0, line_w: float = 2.4, tint: float = 0.0, extra_alpha: float = 1.0) -> void:
	var L := light_dir.normalized() if light_dir.length() > 0.01 else light
	# the key light is global; callers' direction only nudges it
	L = (light + L * 0.35).normalized()
	form_fill(ci, pts, tone, shade, seed_v, origin, axis, L, tint)
	contour(ci, pts, line_w, seed_v, L)

## A single wobbly graphite stroke.
static func stroke(ci: CanvasItem, a: Vector2, b: Vector2, w: float = 2.0, seed_v: float = 0.0, alpha: float = 0.9, amp: float = 1.2) -> void:
	var m := (a + b) * 0.5 + jit(7, seed_v, amp * 1.3)
	var pts := PackedVector2Array([a + jit(1, seed_v, amp), m, b + jit(3, seed_v, amp)])
	ci.draw_polyline(smooth(pts, 4, false), Color(GRAPHITE.r, GRAPHITE.g, GRAPHITE.b, alpha), w, true)

static func curve(ci: CanvasItem, ctrl: PackedVector2Array, w: float = 2.0, seed_v: float = 0.0, alpha: float = 0.9, amp: float = 0.8, col: Color = GRAPHITE) -> void:
	var pts := PackedVector2Array()
	for i in ctrl.size():
		pts.append(ctrl[i] + jit(i, seed_v, amp))
	ci.draw_polyline(smooth(pts, 4, false), Color(col.r, col.g, col.b, alpha), w, true)

## Short parallel hatch strokes inside a rotated box (used for hair, stubble, crowd, shading accents).
static func hatch_patch(ci: CanvasItem, center: Vector2, half: Vector2, ang: float, count: int, seed_v: float, w: float = 1.3, alpha: float = 0.7, col: Color = GRAPHITE) -> void:
	var segs := PackedVector2Array()
	var d := Vector2(cos(ang), sin(ang))
	var nrm := Vector2(-d.y, d.x)
	for i in count:
		var u := (float(i) + 0.5) / float(count) * 2.0 - 1.0
		var len_k := 0.55 + 0.45 * hash01(seed_v * 13.0 + float(i))
		var off := nrm * (u * half.y) + d * ((hash01(seed_v + float(i) * 3.1) - 0.5) * half.x * 0.5)
		var a := center + off - d * half.x * len_k
		var b := center + off + d * half.x * len_k
		segs.append(a + jit(i, seed_v, 0.7))
		segs.append(b + jit(i + 50, seed_v, 0.7))
	for k in range(0, segs.size(), 2):                  # draw_line, not draw_multiline: multilines vanish inside a CanvasGroup
		ci.draw_line(segs[k], segs[k + 1], Color(col.r, col.g, col.b, alpha), w, true)

static func dot_cloud(ci: CanvasItem, center: Vector2, rx: float, ry: float, count: int, seed_v: float, alpha: float = 0.6) -> void:
	for i in count:
		var a := hash01(seed_v + float(i) * 1.7) * TAU
		var r := sqrt(hash01(seed_v * 3.0 + float(i) * 2.3))
		var p := center + Vector2(cos(a) * rx * r, sin(a) * ry * r)
		ci.draw_circle(p, 0.9, Color(GRAPHITE.r, GRAPHITE.g, GRAPHITE.b, alpha))
