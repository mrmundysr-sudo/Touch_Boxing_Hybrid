class_name HybridRenderer
extends CharacterRenderer
## Illustrated fighter: approved artwork parts driven by the SAME procedural pose as the pencil renderer.
##   torso      grid-mesh warp (lean about the waist, crouch squash, breathing expansion, shoulder twist)
##   arms       SkinnedStrip along a two-bone IK chain (shoulder -> elbow -> wrist): bends, never separates
##   gloves     sprites aimed down the forearm, scaled by the animator's depth (punch toward/away from camera)
##   head       front: 5 illustrated expressions chosen from the live combat state, cross-faded, squashed on hits
##              back : hair + headband + knot whose tails swing on a spring
##   damage     multiply-blended bruise / scrape / (optional) blood art placed on VisualCondition's hit regions
##   shading    fighter.gdshader: warm rim light from the ring lamps, hit flash, sweat sheen
## Combat timing is never touched: everything here reads pose / condition / snapshot only.

const A := Fighter.Act

var snap: Dictionary = {}
static var debug_rig: bool = OS.get_environment("TB_DEBUG_RIG") == "1"
var flash: float = 0.0
var _who: String = "bruno"
var _hy: Dictionary = {}
var _expr_cur: String = "confident"
var _expr_prev: String = "confident"
var _expr_blend: float = 1.0
var _expr_hold: float = 0.0
var _tail_a: float = 0.0
var _tail_v: float = 0.0
var _prev_head := Vector2.ZERO
var _ovl: _Overlay
var _ov_cmds: Array = []
var _mat: ShaderMaterial
var _hit_squash: float = 0.0
var _t_prev: float = 0.0

class _Overlay extends Node2D:
	var host: HybridRenderer
	func _draw() -> void:
		for c in host._ov_cmds:
			var t: Texture2D = c.tex
			draw_set_transform(c.pos, c.rot, c.scl)
			draw_texture(t, -Vector2(t.get_width(), t.get_height()) * 0.5, Color(1, 1, 1, c.amt))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/fighter.gdshader")
	material = _mat
	_ovl = _Overlay.new()
	_ovl.host = self
	var om := ShaderMaterial.new()
	om.shader = load("res://shaders/multiply_overlay.gdshader")
	_ovl.material = om
	add_child(_ovl)

func _process(_dt: float) -> void:
	queue_redraw()
	_ovl.queue_redraw()

func _P() -> Dictionary:
	if _hy.is_empty():
		_hy = params.hy
		_who = params.id if params.id == "kid" else "bruno"
	return _hy

# ------------------------------------------------------------------ skeleton

var _k_t: float = 1.0
var _neck_tex := Vector2.ZERO
var _waist_rest := Vector2.ZERO
var _head_anchor := Vector2.ZERO
var _head_rot: float = 0.0

func _solve_h() -> void:
	var hy := _P()
	var tname := _who + "_torso"
	_k_t = hy.torso_k
	_neck_tex = HybridAssets.pivot(tname, "neck")
	var waist_tex := HybridAssets.pivot(tname, "waist")
	_waist_rest = (waist_tex - _neck_tex) * _k_t
	_o = pose.root + Vector2(0.0, pose.crouch * float(hy.crouch_px))
	var ysc := 1.0 - 0.12 * pose.crouch
	var t_o := Transform2D(0.0, _o + _waist_rest)
	var rot := Transform2D(pose.lean, Vector2.ZERO)
	var sc := Transform2D(Vector2(1, 0), Vector2(0, ysc), Vector2.ZERO)
	_xf = t_o * rot * sc * Transform2D(0.0, -_waist_rest)
	var br := pose.breath * (cond.breath_amp if cond != null else 0.3)
	for i in 2:
		var sp := (HybridAssets.pivot(tname, "shoulder_l" if i == 0 else "shoulder_r") - _neck_tex) * _k_t
		sp += Vector2(pose.twist * 10.0 * (1.0 if params.front else -1.0), pose.shoulder_drop * 0.6 - br * 3.0)
		sp.x *= 1.0 - 0.10 * absf(pose.twist)
		_sh[i] = _xf * sp
	var ha: Vector2 = hy.head_anchor
	_head_anchor = _xf * (ha + Vector2(pose.twist * 6.0, 0.0)) + pose.head_off * float(hy.head_follow)
	_head_rot = pose.head_tilt + pose.lean * 0.35
	_head = _head_anchor + Vector2(0.0, -float(hy.head_center_up)).rotated(_head_rot)
	# gloves + two-bone IK elbows
	for i in 2:
		var side := "l" if i == 0 else "r"
		var sd: Dictionary = HybridAssets.strip(_who + "/arm_" + side)
		var L := _strip_lengths(sd)
		var l1: float = L[0] * float(hy.arm_k)
		var l2: float = L[1] * float(hy.arm_k)
		var g: Vector2 = _o + pose.glove_pos[i]
		var s: Vector2 = _sh[i]
		var gd := _glove_cuff_dist(i) * float(hy.glove_k) * pose.glove_scale[i]
		var reach: float = (l1 + l2 + gd) * float(hy.reach)
		if g.distance_to(s) > reach:
			g = s + (g - s).normalized() * reach
		_gl[i] = g
		# elbow: pseudo-3D IK keeps the illustrated bone lengths; gloves held in front of the body get depth
		# instead of folding the arm flat. The animator's 2D bow steers the pole (elbows down / out).
		var bow: Vector2 = pose.elbow_bow[i]
		var pv: Vector3 = hy.pole
		var bn := bow.normalized() if bow.length() > 1.0 else Vector2(0, 1)
		var pole := Vector3(pv.x * (-1.0 if i == 0 else 1.0), pv.y, pv.z).normalized() + Vector3(bn.x, bn.y, 0.0) * float(hy.bow_mix)
		var dsign := 1.0 if params.front else -1.0
		var w := g - (g - s).normalized() * gd
		# raised gloves (blocking / high guard) sit further in front of the body: more depth, tucked elbows
		var comfort: float = float(hy.comfort) + 0.22 * clampf((s.y - g.y) / 120.0, 0.0, 1.0)
		var r: Array = SkinnedStrip.ik3(s, w, l1, l2, comfort, dsign, pole)
		var e: Vector2 = r[0]
		var dir := (g - e).normalized()
		w = g - dir * gd
		r = SkinnedStrip.ik3(s, w, l1, l2, comfort, dsign, pole)
		e = r[0]
		_wz[i] = float(r[2])
		_el[i] = e
		_wr[i] = w
		_stretch[i] = clampf((s.distance_to(e) + e.distance_to(w)) / maxf(l1 + l2, 1.0), 1.0, 3.0)

var _wr: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _wz: Array[float] = [0.0, 0.0]
static var _len_cache: Dictionary = {}

## Straight bone lengths measured on the art (joint -> elbow -> wrist), matching SkinnedStrip's skinning frame.
static func _strip_lengths(sd: Dictionary) -> Array:
	var key: String = sd.tex
	if _len_cache.has(key):
		return _len_cache[key]
	var pts: Array = sd.pts
	var n := pts.size()
	var ke: int = sd.elbow
	var acc := 0.0
	var j := 0
	var cap: float = float(sd.get("cap", 0.0))
	while j < ke and acc < cap:
		acc += Vector2(pts[j + 1][0], pts[j + 1][1]).distance_to(Vector2(pts[j][0], pts[j][1]))
		j += 1
	var S := Vector2(pts[j][0], pts[j][1])
	var E := Vector2(pts[ke][0], pts[ke][1])
	var W := Vector2(pts[n - 1][0], pts[n - 1][1])
	_len_cache[key] = [S.distance_to(E), E.distance_to(W)]
	return _len_cache[key]

func _glove_part(i: int) -> String:
	return _who + "/glove_" + ("l" if i == 0 else "r")

func _glove_cuff_dist(i: int) -> float:
	var gp := _glove_part(i)
	return HybridAssets.pivot(gp, "center").distance_to(HybridAssets.pivot(gp, "cuff"))

# ------------------------------------------------------------------ draw

static var prof_us: int = 0
static var prof_n: int = 0

func _draw() -> void:
	if params == null or cond == null:
		return
	var t0 := Time.get_ticks_usec()
	_draw_all()
	prof_us += Time.get_ticks_usec() - t0
	prof_n += 1

func _draw_all() -> void:
	var dt := clampf(time - _t_prev, 0.0, 0.05)
	_t_prev = time
	_solve_h()
	_update_state(dt)
	_ov_cmds.clear()
	_mat.set_shader_parameter("flash", flash)
	_mat.set_shader_parameter("wet", cond.sweat * 0.8)
	_mat.set_shader_parameter("flush", clampf(cond.distress * 0.25 + cond.exhaustion * 0.15, 0.0, 0.35))
	if params.front:
		_draw_h_lower()
		_draw_torso()
		_draw_head_front()
		_draw_telegraph()          # behind the gloves, so it frames them instead of covering them
		_draw_smear()
		for i in 2:
			_draw_arm(i)
	else:
		_draw_h_lower()
		_draw_smear()
		for i in 2:
			_draw_arm(i)
		_draw_torso()
		_draw_head_back()
	_queue_damage()
	_draw_sweat()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if debug_rig:
		if Engine.get_process_frames() % 30 == 2:
			print(_who, " o=", _o, " sh=", _sh, " el=", _el, " wr=", _wr, " gl=", _gl, " gs=", pose.glove_scale, " head=", _head_anchor)
		for i in 2:
			draw_polyline(PackedVector2Array([_sh[i], _el[i], _wr[i], _gl[i]]), Color(0, 1, 0), 3.0)
			for q in [_sh[i], _el[i], _wr[i], _gl[i]]:
				draw_circle(q, 6.0, Color(1, 0, 1))
		draw_circle(_head_anchor, 7.0, Color(0, 1, 1))
		draw_circle(_o, 7.0, Color(1, 1, 0))
	_update_trail()

func _update_state(dt: float) -> void:
	flash = move_toward(flash, 0.0, dt * 5.0)
	_hit_squash = move_toward(_hit_squash, 0.0, dt * 4.0)
	_expr_hold += dt
	_expr_blend = move_toward(_expr_blend, 1.0, dt * 12.0)
	var want := _wanted_expression()
	if want != _expr_cur and (_expr_hold > 0.14 or want in ["stunned", "hurt"]):
		_expr_prev = _expr_cur
		_expr_cur = want
		_expr_blend = 0.0
		_expr_hold = 0.0
	# headband tails: spring driven by head velocity
	var hv := (_head - _prev_head) / maxf(dt, 0.001)
	_prev_head = _head
	_tail_v += (-60.0 * _tail_a - 7.0 * _tail_v - hv.x * 0.012) * dt
	_tail_a = clampf(_tail_a + _tail_v * dt, -0.7, 0.7)

func hit(power: float) -> void:
	flash = clampf(0.55 + power * 0.25, 0.0, 1.0)
	_hit_squash = clampf(power, 0.3, 1.0)

func _wanted_expression() -> String:
	var act: int = snap.get("act", A.NONE)
	var blood := GameSettings.blood_full
	var squint: float = float(pose.expr.get("squint", 0.0))
	if act in [A.DOWN, A.GETUP, A.STAGGER, A.STUN]:
		return "stunned"
	if act == A.LOSE:
		return "hurt" if blood else "stunned"
	if act == A.WIN:
		return "angry"
	if squint > 0.55:
		return "hurt" if (blood and cond.wear > 0.3) else "stunned"
	if act == A.PUNCH:
		return "angry"
	if act in [A.BLOCK, A.DUCK, A.DODGE]:
		return "focused"
	if cond.wear > 0.62 and blood:
		return "hurt"
	if cond.wear > 0.35 or cond.exhaustion > 0.45:
		return "focused"
	return "confident"

func _draw_h_lower() -> void:
	var hy := _P()
	var sk: float = hy.shorts_k
	var spn := _who + "_shorts"
	var sh_t := HybridAssets.tex(HybridAssets.part(spn).tex)
	var sp := HybridAssets.pivot(spn, "waist")
	var waist := _xf * (_waist_rest + Vector2(0.0, float(hy.shorts_dy)))
	var hip_rot := pose.lean * (0.45 + 0.5 * pose.fall)
	if params.front:
		# legs under the shorts (only the thighs are usually on screen)
		for i in 2:
			var ln := "bruno_leg_" + ("l" if i == 0 else "r")
			var lt := HybridAssets.tex(HybridAssets.part(ln).tex)
			var hp := HybridAssets.pivot(ln, "hip")
			var sgn := -1.0 if i == 0 else 1.0
			var hip := waist + Vector2(sgn * float(hy.hip_dx), float(hy.hip_dy)).rotated(hip_rot)
			HybridAssets.draw_pivoted(self, lt, hp, hip, hip_rot + sgn * 0.06 - pose.root.x * 0.0004, Vector2.ONE * float(hy.leg_k))
	HybridAssets.draw_pivoted(self, sh_t, sp, waist, hip_rot, Vector2(sk * (1.0 + 0.02 * pose.breath), sk))

func _draw_torso() -> void:
	var hy := _P()
	var t := HybridAssets.tex(HybridAssets.part(_who + "_torso").tex)
	var br := pose.breath * (cond.breath_amp if cond != null else 0.3)
	var th := _waist_rest.y
	var tw := pose.twist * (1.0 if params.front else -1.0)
	var k := _k_t
	var neck := _neck_tex
	var xf := _xf
	var warp := func(tp: Vector2) -> Vector2:
		var r := (tp - neck) * k
		var v := clampf(r.y / maxf(th, 1.0), -0.3, 1.0)
		var chest := 1.0 - smoothstep(0.25, 0.85, v)
		r.x *= 1.0 + 0.03 * br * chest
		r.y -= br * 3.0 * chest
		r.x += tw * 12.0 * (1.0 - clampf(v, 0.0, 1.0))
		return xf * r
	SkinnedStrip.draw_grid(self, t, 6, 7, warp)

func _draw_head_front() -> void:
	var hy := _P()
	var hk: float = hy.head_k
	var sq := Vector2(1.0 + 0.07 * _hit_squash, 1.0 - 0.07 * _hit_squash)
	if _expr_blend < 1.0:
		_draw_head_tex(_expr_prev, hk, sq, 1.0)
	_draw_head_tex(_expr_cur, hk, sq, _expr_blend if _expr_blend < 1.0 else 1.0)

func _draw_head_tex(expr: String, hk: float, sq: Vector2, a: float) -> void:
	var d := HybridAssets.head("bruno", expr)
	if d.is_empty():
		return
	var t := HybridAssets.tex(d.tex)
	var norm: float = float(_P().head_width) / maxf(float(d.width), 1.0)
	var piv := Vector2(d.neck[0], d.neck[1])
	HybridAssets.draw_pivoted(self, t, piv, _head_anchor, _head_rot, sq * hk * norm, Color(1, 1, 1, a))

func _draw_head_back() -> void:
	var hy := _P()
	var hk: float = hy.head_k
	var hair := HybridAssets.part("kid_hair_back")
	var ht := HybridAssets.tex(hair.tex)
	var hb := HybridAssets.pivot("kid_hair_back", "bottom")
	var sq := Vector2(1.0 + 0.05 * _hit_squash, 1.0 - 0.05 * _hit_squash)
	var base := _head_anchor
	# hair ball sits on the neck
	HybridAssets.draw_pivoted(self, ht, hb, base, _head_rot, sq * hk)
	# headband wraps the back of the head
	var band := HybridAssets.part("kid_band")
	var bt := HybridAssets.tex(band.tex)
	var hc := HybridAssets.pivot("kid_hair_back", "center")
	var band_pos := base + ((hc - hb) * hk + Vector2(0.0, float(hy.band_dy))).rotated(_head_rot)
	var bw := float(ht.get_width()) * hk * 0.86 / float(bt.get_width())
	HybridAssets.draw_pivoted(self, bt, HybridAssets.pivot("kid_band", "center"), band_pos, _head_rot, Vector2(bw, hk * 0.9))
	# knot + tails (secondary motion)
	var kt := HybridAssets.tex(HybridAssets.part("kid_knot").tex)
	var kp := HybridAssets.pivot("kid_knot", "knot")
	HybridAssets.draw_pivoted(self, kt, kp, band_pos + Vector2(float(hy.knot_dx), -4.0).rotated(_head_rot), _head_rot + float(hy.knot_rot) + _tail_a, Vector2.ONE * hk * 0.85)

func _draw_arm(i: int) -> void:
	var hy := _P()
	var side := "l" if i == 0 else "r"
	var sd := HybridAssets.strip(_who + "/arm_" + side)
	var t := HybridAssets.tex(sd.tex)
	var gs: float = pose.glove_scale[i]
	var persp := 1.0 + _wz[i] / float(hy.persp)
	SkinnedStrip.draw_limb(self, t, sd, _sh[i], _el[i], _wr[i], float(hy.arm_k), clampf(lerpf(1.0, gs, 0.45) * persp, 0.7, 1.35))
	# glove: cuff -> centre direction aligned with the forearm
	var gp := _glove_part(i)
	var gt := HybridAssets.tex(HybridAssets.part(gp).tex)
	var c := HybridAssets.pivot(gp, "center")
	var cu := HybridAssets.pivot(gp, "cuff")
	var tex_dir := (c - cu).normalized()
	var dir := (_gl[i] - _el[i]).normalized()
	var rot := dir.angle() - tex_dir.angle() + pose.glove_roll[i]
	var gk: float = float(hy.glove_k) * gs
	HybridAssets.draw_pivoted(self, gt, c, _gl[i], rot, Vector2(gk, gk))

# ------------------------------------------------------------------ damage + sweat

## Face/torso hit regions in fractions of the head texture (front) or torso texture.
const FACE := {"eye_l": Vector2(0.37, 0.47), "eye_r": Vector2(0.63, 0.47), "cheek_l": Vector2(0.30, 0.62), "cheek_r": Vector2(0.70, 0.62),
	"nose": Vector2(0.52, 0.58), "lip": Vector2(0.5, 0.76), "chin": Vector2(0.5, 0.86), "brow_l": Vector2(0.36, 0.38), "brow_r": Vector2(0.64, 0.38)}
const BODY_F := {"rib_l": Vector2(0.30, 0.62), "rib_r": Vector2(0.70, 0.62), "chest": Vector2(0.5, 0.40), "belly": Vector2(0.5, 0.82),
	"shoulder_l": Vector2(0.12, 0.42), "shoulder_r": Vector2(0.88, 0.42)}
const BODY_B := {"shoulder_l": Vector2(0.18, 0.30), "shoulder_r": Vector2(0.82, 0.30), "back": Vector2(0.5, 0.50), "rib_l": Vector2(0.28, 0.62), "rib_r": Vector2(0.72, 0.62)}

func _queue_damage() -> void:
	var hy := _P()
	var blood := GameSettings.blood_full
	var bruise := HybridAssets.fx_tex("ov_bruise_purple")
	var fresh := HybridAssets.fx_tex("ov_bruise_red")
	var scratch := HybridAssets.fx_tex("ov_scratch")
	var drip := HybridAssets.fx_tex("ov_blood_drip")
	# torso regions
	var tt := HybridAssets.tex(HybridAssets.part(_who + "_torso").tex)
	var tsz := Vector2(tt.get_width(), tt.get_height())
	var map: Dictionary = BODY_F if params.front else BODY_B
	for r in map:
		var v := cond.region(r)
		if v < 0.05:
			continue
		var tp: Vector2 = map[r] * tsz
		var p := _xf * ((tp - _neck_tex) * _k_t)
		var s := (0.35 + 0.45 * v) * _k_t
		_ov_cmds.append({"tex": bruise if cond.wear > 0.3 else fresh, "pos": p, "rot": pose.lean, "scl": Vector2(s, s * 0.8), "amt": clampf(v * 1.1, 0.0, 0.85)})
		if v > 0.55 and cond.wear > 0.45:
			_ov_cmds.append({"tex": scratch, "pos": p + Vector2(8, -4), "rot": pose.lean + 0.4, "scl": Vector2(s, s) * 0.6, "amt": clampf((v - 0.5) * 1.6, 0.0, 0.8)})
	if not params.front:
		return
	# face regions follow the head (any expression texture: positions are normalised)
	var d := HybridAssets.head("bruno", _expr_cur)
	var norm: float = float(hy.head_width) / maxf(float(d.width), 1.0) * float(hy.head_k)
	var hsz := Vector2(d.size[0], d.size[1])
	var piv := Vector2(d.neck[0], d.neck[1])
	for r in FACE:
		var v := cond.region(r)
		if v < 0.05:
			continue
		var fp: Vector2 = (FACE[r] * hsz - piv) * norm
		var p := _head_anchor + fp.rotated(_head_rot)
		var s := (0.16 + 0.22 * v) * norm * 1.6
		_ov_cmds.append({"tex": bruise if cond.wear > 0.25 else fresh, "pos": p, "rot": _head_rot, "scl": Vector2(s, s * 0.75), "amt": clampf(v, 0.0, 0.8)})
		if blood and v > 0.6 and (r == "nose" or r.begins_with("brow") or r == "lip"):
			var dp := p + Vector2(0, 30.0 * norm).rotated(_head_rot)
			_ov_cmds.append({"tex": drip, "pos": dp, "rot": _head_rot, "scl": Vector2(0.28, 0.4) * norm * 1.6, "amt": clampf((v - 0.55) * 1.8, 0.0, 0.75)})
		elif v > 0.6 and (r.begins_with("brow") or r.begins_with("cheek")):
			_ov_cmds.append({"tex": scratch, "pos": p, "rot": _head_rot + 0.5, "scl": Vector2(0.22, 0.22) * norm * 1.6, "amt": clampf((v - 0.55) * 1.6, 0.0, 0.7)})

func _draw_sweat() -> void:
	if cond.sweat < 0.08:
		return
	var n := int(1.0 + cond.sweat * 6.0)
	var hy := _P()
	var spread: float = float(hy.head_width) * float(hy.head_k) * 0.45
	for i in n:
		var ph := fmod(time * (0.5 + 0.35 * Pencil.hash01(float(i) * 3.7)) + Pencil.hash01(float(i) * 1.3), 1.0)
		var x := (Pencil.hash01(float(i) * 5.1) - 0.5) * 2.0 * spread
		var p := _head + Vector2(x, -spread * 0.6 + ph * spread * 2.2)
		var a := (1.0 - ph) * 0.85 * cond.sweat
		var r := 3.2 + 2.0 * Pencil.hash01(float(i) * 9.3)
		draw_colored_polygon(Pencil.ellipse(p, r, r * 1.5, 0.0, 10), Color(0.85, 0.92, 1.0, a * 0.6))
		draw_arc(p, r * 1.2, 0.0, TAU, 12, Color(0.25, 0.22, 0.2, a * 0.7), 1.2, true)
		draw_circle(p + Vector2(-r * 0.3, -r * 0.5), r * 0.35, Color(1, 1, 1, a))

## Glove trail bookkeeping (the base class draws graphite lines here; the illustrated look draws a smear
## BEHIND the arm instead, see _draw_smear).
func _update_trail() -> void:
	for i in 2:
		var t: Array = _trail[i]
		t.push_front(_gl[i])
		if t.size() > 4:
			t.pop_back()

## Motion smear: a short, soft, translucent wedge trailing a fast glove, drawn before the arm so the glove
## sits on top of it (frames the motion instead of covering the glove).
func _draw_smear() -> void:
	for i in 2:
		var t: Array = _trail[i]
		if t.size() < 3:
			continue
		var v: Vector2 = _gl[i] - t[1]
		var speed := v.length()
		if speed < 50.0:
			continue
		var a := clampf((speed - 50.0) / 260.0, 0.0, 0.22)
		var dir := v / speed
		var nr := Vector2(-dir.y, dir.x)
		var r := 40.0 * float(_P().glove_k) * pose.glove_scale[i]
		var tail: Vector2 = _gl[i] - dir * minf(speed * 1.6, 170.0)
		var c0 := Color(1.0, 0.93, 0.78, a)
		var c1 := Color(1.0, 0.93, 0.78, 0.0)
		draw_polygon(PackedVector2Array([_gl[i] + nr * r, _gl[i] - nr * r, tail - nr * r * 0.3, tail + nr * r * 0.3]), PackedColorArray([c0, c0, c1, c1]))

## Attack tell (presentation only, combat timing untouched): while Bruno winds up, a warm glow builds behind
## the punching glove; the haymaker glows red and flashes a "!" over his head. Reads at a glance on a phone.
func _draw_telegraph() -> void:
	if snap.get("act", -1) != A.PUNCH or int(snap.get("phase", -1)) != Fighter.Phase.START:
		return
	var dur: Array = snap.dur
	var u := clampf(float(snap.t) / maxf(float(dur[0]), 0.001), 0.0, 1.0)
	var hi := 0 if int(snap.side) < 0 else 1
	var special := int(snap.move_type) == GameAction.Type.SPECIAL
	var col := Color(1.0, 0.25, 0.12) if special else Color(1.0, 0.78, 0.35)
	var p: Vector2 = _gl[hi]
	var r := 70.0 * float(_P().glove_k) * (0.6 + 0.6 * u)
	var a := (0.18 + 0.32 * u) * (1.0 if special else 0.75)
	for k in 4:
		draw_circle(p, r * (1.0 - 0.2 * float(k)), Color(col.r, col.g, col.b, a * (0.25 + 0.2 * float(k))))
	if special:
		var ex := HybridAssets.fx_tex("excl")
		if ex != null:
			var s := 0.55 + 0.15 * sin(time * 30.0)
			HybridAssets.draw_pivoted(self, ex, Vector2(ex.get_width(), ex.get_height()) * 0.5, _head + Vector2(0, -150), 0.1 * sin(time * 20.0), Vector2(s, s))
