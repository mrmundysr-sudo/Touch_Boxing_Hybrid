class_name SkinnedStrip
extends RefCounted
static var debug_wire: bool = OS.get_environment("TB_DEBUG_WIRE") == "1"
## Mesh deformation for illustrated limbs. A limb texture carries a measured centre line
## (shoulder -> elbow -> wrist, with half widths to each side). At runtime the same centre line is laid along
## the live joint chain and the texture is mapped across it as one continuous triangle strip, so the limb bends
## smoothly at the joint (no cut-out seam, no detached pieces) and can foreshorten / swell toward the camera.
## Also provides a generic grid-mesh warp for torsos (breathing, twist, lean).

## Linear-blend skinned limb (the technique Spine / DragonBones use for mesh deformation).
## A grid mesh covers the limb texture; every vertex is expressed in the local frame of the upper-arm bone
## (joint -> elbow) and of the forearm bone (elbow -> wrist), measured on the art, and weighted between them
## around the elbow. At runtime each bone is rotated / stretched onto the live chain s -> e -> w and the vertex
## is the weighted blend, so the drawing keeps its own curvature and shading, the elbow bends smoothly, and the
## limb can never separate.
##   k         : rig px per texture px (thickness)
##   end_swell : thickness multiplier reached at the wrist (perspective: toward / away from the camera)
static var _mesh_cache: Dictionary = {}

static func _limb_mesh(t: Texture2D, data: Dictionary) -> Dictionary:
	var key: String = data.tex
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var pts: Array = data.pts
	var n := pts.size()
	var ke: int = data.elbow
	# bones measured on the art: joint (cap below the dome top), elbow, wrist
	var tl := PackedFloat32Array()
	tl.resize(n)
	for i in range(1, n):
		tl[i] = tl[i - 1] + Vector2(pts[i][0], pts[i][1]).distance_to(Vector2(pts[i - 1][0], pts[i - 1][1]))
	var cap: float = float(data.get("cap", 0.0))
	var j := 0
	while j < ke and tl[j] < cap:
		j += 1
	var S := Vector2(pts[j][0], pts[j][1])
	var E := Vector2(pts[ke][0], pts[ke][1])
	var W := Vector2(pts[n - 1][0], pts[n - 1][1])
	var cols_n := 10
	var rows_n := 22
	var tw := float(t.get_width())
	var th := float(t.get_height())
	var tp := PackedVector2Array()
	var uv := PackedVector2Array()
	var lu := PackedVector2Array()
	var ll := PackedVector2Array()
	var wt := PackedFloat32Array()
	var ax_u := (E - S).normalized()
	var ax_l := (W - E).normalized()
	var len_u := S.distance_to(E)
	var len_l := E.distance_to(W)
	for r in rows_n + 1:
		for q in cols_n + 1:
			var p := Vector2(tw * float(q) / float(cols_n), th * float(r) / float(rows_n))
			tp.append(p)
			uv.append(Vector2(float(q) / float(cols_n), float(r) / float(rows_n)))
			var du := p - S
			var dl := p - E
			lu.append(Vector2(du.dot(ax_u) / len_u, du.dot(Vector2(-ax_u.y, ax_u.x))))
			ll.append(Vector2(dl.dot(ax_l) / len_l, dl.dot(Vector2(-ax_l.y, ax_l.x))))
			# weight by which bone the point is closer to (signed distance past the elbow plane, softened)
			var bis := (ax_u + ax_l).normalized()
			var side := (p - E).dot(bis)
			wt.append(smoothstep(-0.16 * len_u, 0.16 * len_u, side))
	# keep only cells that contain visible texels (empty cells far from the bones would otherwise be
	# stretched into thin slivers when the limb bends)
	var img := t.get_image()
	if img != null and img.is_compressed():
		img.decompress()
	var idx := PackedInt32Array()
	var stride := cols_n + 1
	for r in rows_n:
		for q in cols_n:
			if img != null and not _cell_has_alpha(img, q, r, cols_n, rows_n):
				continue
			var i0 := r * stride + q
			idx.append_array([i0, i0 + 1, i0 + stride, i0 + 1, i0 + stride + 1, i0 + stride])
	var m := {"uv": uv, "lu": lu, "ll": ll, "w": wt, "idx": idx, "v": tp, "wv": W, "ev": E}
	_mesh_cache[key] = m
	return m

static func _cell_has_alpha(img: Image, q: int, r: int, cn: int, rn: int) -> bool:
	var w := img.get_width()
	var h := img.get_height()
	var x0 := int(float(w) * float(q) / float(cn))
	var x1 := int(float(w) * float(q + 1) / float(cn))
	var y0 := int(float(h) * float(r) / float(rn))
	var y1 := int(float(h) * float(r + 1) / float(rn))
	var y := y0
	while y < y1:
		var x := x0
		while x < x1:
			if img.get_pixel(mini(x, w - 1), mini(y, h - 1)).a > 0.04:
				return true
			x += 2
		y += 2
	return false

static func draw_limb(ci: CanvasItem, t: Texture2D, data: Dictionary, s: Vector2, e: Vector2, w: Vector2, k: float,
		end_swell: float = 1.0, col: Color = Color.WHITE) -> void:
	if t == null or data.is_empty():
		return
	var m := _limb_mesh(t, data)
	var au := (e - s)
	var al := (w - e)
	var nu := Vector2(-au.y, au.x).normalized()
	var nl := Vector2(-al.y, al.x).normalized()
	var lu: PackedVector2Array = m.lu
	var ll: PackedVector2Array = m.ll
	var wt: PackedFloat32Array = m.w
	var cnt := lu.size()
	var verts := PackedVector2Array()
	verts.resize(cnt)
	var cols := PackedColorArray()
	cols.resize(cnt)
	for i in cnt:
		var a := lu[i]
		var b := ll[i]
		var su := lerpf(1.0, end_swell, clampf(a.x, 0.0, 1.0) * 0.4)
		var sl := lerpf(lerpf(1.0, end_swell, 0.4), end_swell, clampf(b.x, 0.0, 1.0))
		var pu := s + au * a.x + nu * a.y * k * su
		var pl := e + al * b.x + nl * b.y * k * sl
		verts[i] = pu.lerp(pl, wt[i])
		cols[i] = col
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), m.idx, verts, cols, m.uv, PackedInt32Array(), PackedFloat32Array(), t.get_rid())
	if debug_wire:
		ci.draw_polyline(PackedVector2Array([s, e, w]), Color(1, 0, 1), 2.0)

## Grid warp: draws texture `t` as a cols x rows mesh; `warp` maps a texture-pixel point to its live position.
static func draw_grid(ci: CanvasItem, t: Texture2D, cols_n: int, rows_n: int, warp: Callable, col: Color = Color.WHITE) -> void:
	if t == null:
		return
	var w := float(t.get_width())
	var h := float(t.get_height())
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for r in rows_n + 1:
		for q in cols_n + 1:
			var tp := Vector2(w * float(q) / float(cols_n), h * float(r) / float(rows_n))
			verts.append(warp.call(tp))
			uvs.append(Vector2(float(q) / float(cols_n), float(r) / float(rows_n)))
			cols.append(col)
	var idx := PackedInt32Array()
	var stride := cols_n + 1
	for r in rows_n:
		for q in cols_n:
			var i0 := r * stride + q
			idx.append_array([i0, i0 + 1, i0 + stride, i0 + 1, i0 + stride + 1, i0 + stride])
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, verts, cols, uvs, PackedInt32Array(), PackedFloat32Array(), t.get_rid())

## Two-bone IK: elbow for shoulder s, target g, bone lengths l1/l2, bending toward `hint` side.
## Returns [elbow, reached_target]; when out of reach the chain points straight at the target.
static func ik2(s: Vector2, g: Vector2, l1: float, l2: float, hint: Vector2) -> Array:
	var d := g - s
	var dist := d.length()
	var dir := d / maxf(dist, 0.001)
	if dist >= l1 + l2 - 0.5:
		return [s + dir * l1 * (dist / (l1 + l2)), false]
	dist = maxf(dist, absf(l1 - l2) + 1.0)
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var hgt := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var nrm := Vector2(-dir.y, dir.x)
	if nrm.dot(hint) < 0.0:
		nrm = -nrm
	return [s + dir * a + nrm * hgt, true]

## Pseudo-3D two-bone IK for a camera-facing 2D rig. The 2D target gets a depth z chosen so the arm keeps a
## comfortable bend (`comfort` x full length): gloves held in front of the body come toward (front view) or go
## away from (rear view) the camera instead of folding the arm flat. Solved in 3D with a pole vector, projected
## orthographically. Returns [elbow2d, elbow_z, wrist_z].
static func ik3(s: Vector2, w: Vector2, l1: float, l2: float, comfort: float, depth_sign: float, pole: Vector3) -> Array:
	var L := l1 + l2
	var d2 := s.distance_to(w)
	var zt := sqrt(maxf(0.0, pow(L * comfort, 2.0) - d2 * d2)) * depth_sign
	var S := Vector3(s.x, s.y, 0.0)
	var W := Vector3(w.x, w.y, zt)
	var dv := W - S
	var d := dv.length()
	var dir := dv / maxf(d, 0.001)
	if d >= L - 0.5:
		var e := S + dir * l1 * (d / L)
		return [Vector2(e.x, e.y), e.z, zt]
	d = maxf(d, absf(l1 - l2) + 1.0)
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var pp := pole - dir * pole.dot(dir)
	if pp.length() < 0.001:
		pp = Vector3(0, 1, 0)
	pp = pp.normalized()
	var e3 := S + dir * a + pp * h
	return [Vector2(e3.x, e3.y), e3.z, zt]
