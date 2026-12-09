class_name FaceRenderer
extends RefCounted
## Procedural face / head drawing. All drawing happens in HEAD-LOCAL coordinates (origin = head centre,
## +y down) via draw_set_transform, so the hatching travels with the skull.
##
## Expression dictionary keys (all optional, floats unless noted):
##   brow   -1 worried .. +1 furious      brow_up 0..1 raised
##   eye    0 shut .. 1 wide               squint 0..1 (pain-closed)    lid 0..1 heavy eyelids (tired)
##   mouth  0 closed .. 1 gaping           curve -1 frown .. +1 smirk   teeth 0..1 bared
##   look   Vector2 pupil offset (-1..1)

static func neutral() -> Dictionary:
	return {"brow": 0.3, "brow_up": 0.0, "eye": 0.7, "squint": 0.0, "lid": 0.0, "mouth": 0.0, "curve": -0.2, "teeth": 0.0, "look": Vector2.ZERO}

static func _lerp_expr(e: Dictionary, k: String, d: float) -> float:
	return float(e.get(k, d))

## Smooth head silhouette with swelling from the damage regions.
static func head_outline(P: CharacterParams, cond: VisualCondition) -> PackedVector2Array:
	var w := P.head_w * 0.5
	var h := P.head_h * 0.5
	var jw := 0.70 + 0.22 * P.jaw
	var sw_l := 0.0
	var sw_r := 0.0
	var sw_chin := 0.0
	if cond != null:
		sw_l = maxf(cond.region("cheek_l"), cond.region("eye_l") * 0.6)
		sw_r = maxf(cond.region("cheek_r"), cond.region("eye_r") * 0.6)
		sw_chin = cond.region("chin") * 0.5 + cond.region("lip") * 0.3
	var ctrl := PackedVector2Array([
		Vector2(0, -h),
		Vector2(w * 0.60, -h * 0.90),
		Vector2(w * 0.96, -h * 0.48),
		Vector2(w * 1.00 + sw_r * 9.0, -h * 0.02),
		Vector2(w * (0.94 + 0.05 * P.cheek) + sw_r * 17.0, h * 0.40),
		Vector2(w * jw, h * 0.80),
		Vector2(w * (0.30 + 0.12 * P.jaw), h * 0.98 + sw_chin * 7.0),
		Vector2(0, h * 1.04 + sw_chin * 9.0),
		Vector2(-w * (0.30 + 0.12 * P.jaw), h * 0.98 + sw_chin * 7.0),
		Vector2(-w * jw, h * 0.80),
		Vector2(-w * (0.94 + 0.05 * P.cheek) - sw_l * 17.0, h * 0.40),
		Vector2(-w * 1.00 - sw_l * 9.0, -h * 0.02),
		Vector2(-w * 0.96, -h * 0.48),
		Vector2(-w * 0.60, -h * 0.90),
	])
	return Pencil.smooth(ctrl, 4, true)

static func draw_front(ci: CanvasItem, P: CharacterParams, cond: VisualCondition, expr: Dictionary, center: Vector2, tilt: float, k: float, time: float) -> void:
	ci.draw_set_transform(center, tilt, Vector2(k, k))
	var w := P.head_w * 0.5
	var h := P.head_h * 0.5
	var sd := P.seed_v
	var wear := cond.wear if cond != null else 0.0
	var exh := cond.exhaustion if cond != null else 0.0
	var dis := cond.distress if cond != null else 0.0
	var tone := P.skin_tone + (cond.tone_add() if cond != null else 0.0) * 0.6
	var o := Vector2.ZERO
	var ax := Vector2(1, 0)
	var prev_wash := Pencil.wash
	Pencil.wash = P.skin_wash
	# ---- ears (behind skull)
	for sgn in [-1, 1]:
		var sl := "l" if sgn < 0 else "r"
		var ew := 8.0 + 8.0 * P.ear
		var eh := 19.0 + 12.0 * P.ear
		var swell := cond.region("ear_" + sl) if cond != null else 0.0
		var ec := Vector2(sgn * (w * 1.02 + 3.0), h * 0.02)
		var ear := PackedVector2Array()
		for i in 14:
			var a := TAU * float(i) / 14.0
			var lump := 1.0 + 0.16 * Pencil.hash01(sd * 9.0 + float(i) + sgn) * P.ear + swell * 0.25
			ear.append(ec + Vector2(cos(a) * ew * lump, sin(a) * eh * lump))
		Pencil.part(ci, ear, tone + 0.12 + swell * 0.3, 0.5, sd + sgn, ec, ax, Vector2(-0.7, -0.7), 6.0, 2.0, swell * 0.5)
		Pencil.curve(ci, PackedVector2Array([ec + Vector2(-sgn * 3, -eh * 0.5), ec + Vector2(sgn * ew * 0.35, -eh * 0.1), ec + Vector2(-sgn * 2, eh * 0.45)]), 1.6, sd + 5.0, 0.8)
	# ---- skull
	var outline := head_outline(P, cond)
	Pencil.part(ci, outline, tone, P.shade_k + wear * 0.2, sd, o, ax, Vector2(-0.75, -0.6), 22.0, P.line_w + 0.4)
	# ---- facial planes: soft pencil tone under the brow ridge, in the temples, under the cheekbones and along
	#      the shadow-side jaw. This is what turns a flat head into a structured skull.
	var ex0 := w * (0.34 + 0.14 * P.eye_gap)
	var ey0 := -h * 0.06
	for sgn in [-1, 1]:
		var dark_side := 1.0 if sgn > 0 else 0.55
		Pencil.soft_shadow(ci, Vector2(sgn * ex0, ey0 - h * 0.16), w * 0.50, h * 0.13, 0.0, 0.62 * dark_side + 0.2, 0.9, sd + 60.0 + sgn, o, ax)
		Pencil.soft_shadow(ci, Vector2(sgn * w * 0.84, -h * 0.28), w * 0.14, h * 0.26, 0.0, 0.5 * dark_side, 0.9, sd + 62.0 + sgn, o, ax)
		Pencil.soft_shadow(ci, Vector2(sgn * w * 0.60, h * 0.46), w * 0.22, h * 0.20, 0.5 * sgn, 0.55 * dark_side + 0.1, 0.9, sd + 64.0 + sgn, o, ax)
		Pencil.soft_shadow(ci, Vector2(sgn * w * 0.90, h * 0.50), w * 0.14, h * 0.36, 0.0, 0.62 * dark_side, 0.9, sd + 66.0 + sgn, o, ax)
		Pencil.soft_shadow(ci, Vector2(sgn * w * 0.30, h * 0.92), w * 0.26, h * 0.10, 0.0, 0.5 * dark_side, 0.9, sd + 68.0 + sgn, o, ax)
	Pencil.soft_shadow(ci, Vector2(w * 0.35, -h * 0.62), w * 0.45, h * 0.2, 0.0, 0.35, 0.9, sd + 69.0, o, ax)
	# pore stipple + stubble on lit skin
	Pencil.dot_cloud(ci, Vector2(0, h * 0.2), w * 0.8, h * 0.7, int(14 + 22 * P.muscle), sd + 70.0, 0.22)
	if P.hair == "spiky":                    # front view of the spiky crown (used for the player's portrait)
		var hp := PackedVector2Array()
		for i in 15:                       # spiky outer edge, left to right
			var u := float(i) / 14.0
			var a := lerpf(PI * 1.04, PI * 1.96, u)
			var sp: float = (10.0 if i % 2 == 0 else 2.0) + 20.0 * Pencil.hash01(sd * 17.0 + float(i) * 1.9) * (1.0 if i % 2 == 0 else 0.0)
			hp.append(Vector2(cos(a) * (w + sp), sin(a) * (h + sp) + h * 0.06))
		for i in 8:                        # hairline back right to left
			var u := float(i) / 7.0
			hp.append(Vector2(lerpf(w * 0.95, -w * 0.95, u), -h * 0.45 + sin(u * PI) * 10.0))
		Pencil.wash = P.hair_wash
		Pencil.part(ci, hp, 0.74 + wear * 0.1, 0.9, sd + 6.0, Vector2(0, -h * 0.6), ax, Vector2(-0.7, -0.7), 10.0, 2.4)
		Pencil.wash = P.skin_wash
	if P.hair == "mohawk":
		# shaved sides: faint stubble hatching on the temples
		for sgn in [-1, 1]:
			var side := PackedVector2Array([Vector2(sgn * w * 0.22, -h * 0.92), Vector2(sgn * w * 0.70, -h * 0.80), Vector2(sgn * w * 0.94, -h * 0.40), Vector2(sgn * w * 0.86, -h * 0.20), Vector2(sgn * w * 0.40, -h * 0.55), Vector2(sgn * w * 0.20, -h * 0.62)])
			Pencil.fill(ci, side, 0.36 + wear * 0.2, sd + 3.0 + sgn, o, ax, false, 0.55)
		var fin := PackedVector2Array([Vector2(-w * 0.46, -h * 0.50)])
		var spikes := 11
		for q in spikes:
			var u := float(q) / float(spikes - 1)
			var bell := sin(u * PI)
			var x0 := lerpf(-w * 0.44, w * 0.44, u)
			var base_y := -h * (0.80 + 0.10 * bell)
			var hgt := h * (0.30 + 0.95 * bell * (0.72 + 0.5 * Pencil.hash01(sd * 31.0 + float(q) * 2.7)))
			fin.append(Vector2(x0 - w * 0.03, base_y - hgt * 0.22))
			fin.append(Vector2(x0 + hgt * 0.20 + (Pencil.hash01(float(q) * 4.4) - 0.5) * w * 0.04, base_y - hgt))
		fin.append(Vector2(w * 0.46, -h * 0.50))
		fin.append(Vector2(0, -h * 0.44))
		Pencil.wash = P.hair_wash
		Pencil.part(ci, fin, 0.80, 0.9, sd + 6.0, Vector2(0, -h * 1.0), ax, Vector2(-0.7, -0.7), 8.0, 2.4)
		Pencil.wash = P.skin_wash
		for i in 7:
			var fx := lerpf(-w * 0.18, w * 0.2, float(i) / 6.0)
			Pencil.stroke(ci, Vector2(fx, -h * 0.62), Vector2(fx + (float(i) - 3.0) * 2.5, -h * (1.1 + 0.08 * float(i % 3))), 1.2, sd + 9.0 + float(i), 0.55, 0.6, )
	# bald head shine: a couple of bare-paper highlight strokes on the dome
	if P.hair == "bald":
		Pencil.curve(ci, PackedVector2Array([Vector2(-w * 0.45, -h * 0.72), Vector2(-w * 0.18, -h * 0.9), Vector2(w * 0.12, -h * 0.93)]), 1.2, sd + 2.0, 0.35, 0.5)
	# ---- jaw stubble / shadow overlay
	var jaw_poly := PackedVector2Array([Vector2(-w * 0.9, h * 0.25), Vector2(-w * 0.55, h * 0.45), Vector2(-w * 0.28, h * 0.62), Vector2(w * 0.28, h * 0.62),
		Vector2(w * 0.55, h * 0.45), Vector2(w * 0.9, h * 0.25), Vector2(w * 0.8, h * 0.8), Vector2(0, h * 1.02), Vector2(-w * 0.8, h * 0.8)])
	Pencil.fill(ci, jaw_poly, 0.38 + wear * 0.35, sd + 0.2, o, ax, false, 0.5)
	# ---- geometry anchors
	var ex := w * (0.34 + 0.14 * P.eye_gap)
	var ey := -h * 0.06
	var ew := w * (0.21 + 0.14 * P.eye_size)
	var open: float = clampf(_lerp_expr(expr, "eye", 0.7) - _lerp_expr(expr, "lid", 0.0) * 0.55 - exh * 0.25, 0.0, 1.0)
	var squint: float = _lerp_expr(expr, "squint", 0.0)
	var brow_ang: float = _lerp_expr(expr, "brow", 0.3) + P.scowl * (1.0 - dis)
	var brow_up: float = _lerp_expr(expr, "brow_up", 0.0)
	var look: Vector2 = expr.get("look", Vector2.ZERO)
	# ---- eye sockets / brow ridge shadow
	var socket_tone := 0.5 + wear * 0.4 + exh * 0.2 + P.brow * 0.1
	for sgn in [-1, 1]:
		var sl := "l" if sgn < 0 else "r"
		var bruise := cond.region("eye_" + sl) if cond != null else 0.0
		var ec := Vector2(sgn * ex, ey)
		var sock := Pencil.ellipse(ec + Vector2(0, h * 0.03), ew * 1.75, ew * (0.95 + bruise * 0.35), 0.0, 14)
		Pencil.fill(ci, sock, socket_tone, sd + 0.4 + sgn, ec, ax, false, 0.55 + P.brow * 0.15)
		if bruise > 0.04:                                   # black eye: coloured pencil bruise + swollen lid
			Pencil.fill(ci, Pencil.ellipse(ec + Vector2(0, h * 0.05), ew * (1.7 + bruise * 0.3), ew * (1.1 + bruise * 0.5), 0.0, 14), 0.55 + bruise * 0.4, sd + 9.0, ec, ax, false, 0.35 + bruise * 0.45, 1.0)
		# eyeball
		var eh := ew * 0.62 * maxf(open, 0.06) * (1.0 - bruise * 0.45)
		if squint > 0.55 or eh < ew * 0.07:
			Pencil.curve(ci, PackedVector2Array([ec + Vector2(-ew, 2), ec + Vector2(0, 5 + squint * 2), ec + Vector2(ew, 2)]), 3.0, sd + sgn * 2.0, 0.95)
			Pencil.stroke(ci, ec + Vector2(sgn * ew, 2), ec + Vector2(sgn * ew * 1.35, -3), 1.6, sd + sgn)
		else:
			var lens := Pencil.smooth(PackedVector2Array([ec + Vector2(-ew, 0), ec + Vector2(-ew * 0.5, -eh), ec + Vector2(ew * 0.5, -eh), ec + Vector2(ew, 0), ec + Vector2(ew * 0.5, eh * 0.8), ec + Vector2(-ew * 0.5, eh * 0.8)]), 4, true)
			Pencil.wash = Pencil.W_NONE
			Pencil.fill(ci, lens, 0.02, sd + sgn, ec, ax, true)
			Pencil.wash = P.skin_wash
			var pr := minf(eh * 1.0, ew * 0.52)
			var pc := ec + Vector2(look.x * ew * 0.3, look.y * eh * 0.25 + eh * 0.05)
			ci.draw_circle(pc, pr, Color(0.07, 0.07, 0.09))
			ci.draw_circle(pc + Vector2(-pr * 0.3, -pr * 0.35), pr * 0.28, Color(0.95, 0.93, 0.88))
			Pencil.outline(ci, lens, 2.4, sd + sgn + 1.0, 0.5)
			# heavy upper lid line
			Pencil.stroke(ci, ec + Vector2(-ew * 1.08, -eh * 0.30), ec + Vector2(ew * 1.08, -eh * 0.60), 4.0, sd + 4.0 + sgn, 0.9, 0.5)
		# under-eye bags when tired or beaten
		var bags := clampf(exh * 0.8 + wear * 0.6, 0.0, 1.0)
		if bags > 0.1:
			Pencil.curve(ci, PackedVector2Array([ec + Vector2(-ew * 0.9, eh * 1.2 + 6), ec + Vector2(0, eh * 1.2 + 11 + bags * 3), ec + Vector2(ew * 0.9, eh * 1.2 + 6)]), 1.5, sd + 6.0 + sgn, 0.35 + bags * 0.5)
			if bags > 0.4:
				Pencil.hatch_patch(ci, ec + Vector2(0, eh * 1.2 + 14), Vector2(ew * 0.8, 4.0), 0.3, 4, sd + sgn, 1.0, 0.4 * bags)
		# brow (thick tapered slab)
		var anger := brow_ang
		var by := ey - h * (0.20 + brow_up * 0.12) - ew * 0.15
		var thick := h * (0.09 + 0.09 * P.brow)
		var outer := Vector2(sgn * (ex + ew * 1.5), by - anger * h * 0.04 + (6.0 if exh > 0.5 else 0.0))
		var inner := Vector2(sgn * (ex - ew * 0.95), by + anger * h * 0.15 - brow_up * 4.0)
		var bm := (outer + inner) * 0.5 + Vector2(0, -thick * 0.6)
		var brow_poly := PackedVector2Array([outer + Vector2(0, -thick * 0.4), bm + Vector2(0, -thick), inner + Vector2(0, -thick * 0.9), inner + Vector2(0, thick * 0.7), bm + Vector2(0, thick * 0.4), outer + Vector2(0, thick * 0.6)])
		Pencil.wash = P.hair_wash
		Pencil.fill(ci, brow_poly, 0.72, sd + 7.0 + sgn, o, ax, true)
		Pencil.wash = P.skin_wash
		for q in 9:                                   # individual brow hairs sweeping up and outward
			var uq := (float(q) + 0.5) / 9.0
			var bp := inner.lerp(outer, uq) + Vector2(0, lerpf(thick * 0.2, -thick * 0.2, uq))
			Pencil.stroke(ci, bp + Vector2(0, thick * 0.55), bp + Vector2(sgn * 5.0, -thick * 0.75), 1.5, sd + 80.0 + float(q) + sgn, 0.85, 0.3)
		Pencil.outline(ci, brow_poly, 1.6, sd + 8.0 + sgn, 0.4, Pencil.GRAPHITE, true, false)
		var bb := cond.region("brow_" + sl) if cond != null else 0.0
		if bb > 0.05:
			Pencil.fill(ci, Pencil.ellipse(bm + Vector2(0, 4), ew * 1.3, thick * 1.6, 0.0, 10), 0.6, sd + 12.0, bm, ax, false, 0.3 + bb * 0.5, 1.0)
	# forehead creases
	if brow_up > 0.25 or absf(brow_ang) > 0.5:
		for i in 3:
			var yy := -h * 0.50 - float(i) * h * 0.11
			Pencil.curve(ci, PackedVector2Array([Vector2(-w * 0.45, yy + 3), Vector2(0, yy - 2), Vector2(w * 0.45, yy + 3)]), 1.2, sd + 13.0 + i, 0.35 * maxf(brow_up, 0.5), 0.6)
	# ---- nose
	var nose_y := h * 0.24 + P.nose * 6.0
	var nw := w * (0.22 + 0.14 * P.nose)
	var nb := cond.region("nose") if cond != null else 0.0
	Pencil.curve(ci, PackedVector2Array([Vector2(-ew * 0.25, ey + 4), Vector2(-nw * 0.55 + 2, nose_y * 0.5), Vector2(-nw * 0.9, nose_y - 6)]), 1.8, sd + 14.0, 0.8)
	Pencil.curve(ci, PackedVector2Array([Vector2(ew * 0.25, ey + 4), Vector2(nw * 0.55 + 3, nose_y * 0.5), Vector2(nw * 0.9 + 3 * P.nose, nose_y - 6)]), 1.8, sd + 15.0, 0.8)
	var bulb := PackedVector2Array([Vector2(-nw * 1.05, nose_y), Vector2(-nw * 0.6, nose_y - 9), Vector2(nw * 0.6 + 3, nose_y - 9), Vector2(nw * 1.05 + 3, nose_y), Vector2(nw * 0.6 + 3, nose_y + 8), Vector2(-nw * 0.6, nose_y + 8)])
	var bulb_s := Pencil.smooth(bulb, 4, true)
	Pencil.part(ci, bulb_s, tone + 0.18 + nb * 0.35, 0.6, sd + 16.0, Vector2(0, nose_y), ax, Vector2(-0.7, -0.7), 5.0, 2.0, nb * 0.6)
	Pencil.soft_shadow(ci, Vector2(0, nose_y + 14.0), nw * 1.2, 7.0, 0.0, 0.7, 0.9, sd + 90.0, o, ax)           # shadow under the nose
	Pencil.soft_shadow(ci, Vector2(nw * 0.9, nose_y - 24.0), nw * 0.35, 22.0, 0.0, 0.5, 0.9, sd + 91.0, o, ax)  # shadow side of the bridge
	for sgn in [-1, 1]:
		var nostril := PackedVector2Array([Vector2(sgn * nw * 0.28, nose_y + 4), Vector2(sgn * nw * 0.62, nose_y + 1), Vector2(sgn * nw * 0.78, nose_y + 6), Vector2(sgn * nw * 0.42, nose_y + 9)])
		ci.draw_colored_polygon(nostril, Color(0.08, 0.08, 0.10))
		Pencil.curve(ci, PackedVector2Array([Vector2(sgn * nw * 1.12, nose_y - 2), Vector2(sgn * nw * 1.0, nose_y + 8), Vector2(sgn * nw * 0.55, nose_y + 12)]), 1.8, sd + 92.0 + sgn, 0.8, 0.3)
	# nasolabial folds (deeper when worn)
	var fold_a := 0.35 + wear * 0.5 + exh * 0.3
	for sgn in [-1, 1]:
		Pencil.curve(ci, PackedVector2Array([Vector2(sgn * nw * 1.2, nose_y + 4), Vector2(sgn * w * 0.38, h * 0.40), Vector2(sgn * w * 0.40, h * 0.58)]), 1.5, sd + 17.0 + sgn, fold_a)
	# ---- mouth
	var my := h * 0.64 + (cond.region("lip") * 3.0 if cond != null else 0.0)
	var mw := w * (0.46 + 0.06 * P.jaw)
	var mo: float = clampf(_lerp_expr(expr, "mouth", 0.0) + exh * 0.22, 0.0, 1.0)
	var curve: float = _lerp_expr(expr, "curve", -0.2) - dis * 0.6
	var teeth: float = _lerp_expr(expr, "teeth", 0.0)
	var lipb := cond.region("lip") if cond != null else 0.0
	var corner_y := my - curve * 9.0
	if mo < 0.06 and teeth < 0.1:
		Pencil.curve(ci, PackedVector2Array([Vector2(-mw, corner_y), Vector2(-mw * 0.5, my + 2.0 + curve * -2.0), Vector2(0, my + 3), Vector2(mw * 0.5, my + 2.0 + curve * -2.0), Vector2(mw, corner_y)]), 3.4 + lipb * 2.0, sd + 18.0, 0.95, 0.6)
		Pencil.stroke(ci, Vector2(-mw * 0.35, my + 12), Vector2(mw * 0.35, my + 12), 1.4, sd + 19.0, 0.4)
	else:
		var gap := h * (0.10 + 0.32 * maxf(mo, teeth * 0.5))
		var upper := PackedVector2Array([Vector2(-mw, corner_y), Vector2(-mw * 0.55, my - 4 - teeth * 5), Vector2(0, my - 2 - teeth * 4), Vector2(mw * 0.55, my - 4 - teeth * 5), Vector2(mw, corner_y)])
		var lower := PackedVector2Array([Vector2(mw * 0.85, corner_y + gap * 0.5), Vector2(mw * 0.4, my + gap), Vector2(0, my + gap + 4), Vector2(-mw * 0.4, my + gap), Vector2(-mw * 0.85, corner_y + gap * 0.5)])
		var mouth_poly := Pencil.smooth(upper + lower, 4, true)
		Pencil.wash = Pencil.W_NONE
		Pencil.fill(ci, mouth_poly, 0.97, sd + 20.0, o, ax, true)
		# teeth: upper row and lower row, bared when snarling
		if teeth > 0.05 or mo > 0.3:
			var tw := mw * 0.82
			var tt := PackedVector2Array([Vector2(-tw, corner_y + 2), Vector2(-tw * 0.5, my - 2 - teeth * 3), Vector2(tw * 0.5, my - 2 - teeth * 3), Vector2(tw, corner_y + 2),
				Vector2(tw * 0.75, corner_y + 2 + gap * 0.42), Vector2(-tw * 0.75, corner_y + 2 + gap * 0.42)])
			Pencil.fill(ci, tt, 0.03, sd + 21.0, o, ax, true)
			for i in 9:
				var tx := lerpf(-tw * 0.85, tw * 0.85, float(i) / 8.0)
				Pencil.stroke(ci, Vector2(tx, my - 3 - teeth * 3), Vector2(tx, my + gap * 0.5 - 1), 1.3, sd + 22.0 + i, 0.7, 0.3)
			Pencil.stroke(ci, Vector2(-tw * 0.8, corner_y + gap * 0.3), Vector2(tw * 0.8, corner_y + gap * 0.3), 1.4, sd + 23.0, 0.6, 0.3)
		Pencil.outline(ci, mouth_poly, 3.0 + lipb * 2.0, sd + 24.0, 0.6)
		Pencil.wash = P.skin_wash
	if lipb > 0.1:
		Pencil.fill(ci, Pencil.ellipse(Vector2(0, my + 8), mw * 0.7, 9.0 + lipb * 6.0, 0.0, 12), 0.5, sd + 25.0, o, ax, false, 0.3 + lipb * 0.5, 1.0)
	# chin crease
	Pencil.curve(ci, PackedVector2Array([Vector2(-mw * 0.35, h * 0.86), Vector2(0, h * 0.89 + 2.0), Vector2(mw * 0.35, h * 0.86)]), 1.3, sd + 26.0, 0.4)
	# ---- facial hair
	Pencil.wash = P.hair_wash
	if P.moustache:
		var my0 := nose_y + 10.0
		var mst := Pencil.smooth(PackedVector2Array([
			Vector2(-nw * 0.2, my0 - 1.0), Vector2(-mw * 0.55, my0 + 2.0), Vector2(-mw * 0.98, my0 + 12.0 + h * 0.06), Vector2(-mw * 0.86, my0 + 20.0),
			Vector2(-mw * 0.45, my0 + 17.0), Vector2(0, my0 + 13.0), Vector2(mw * 0.45, my0 + 17.0), Vector2(mw * 0.86, my0 + 20.0),
			Vector2(mw * 0.98, my0 + 12.0 + h * 0.06), Vector2(mw * 0.55, my0 + 2.0), Vector2(nw * 0.2, my0 - 1.0), Vector2(0, my0 + 4.0)]), 3, true)
		Pencil.part(ci, mst, 0.94, 0.8, sd + 50.0, Vector2(0, my0), ax, Vector2(-0.7, -0.7), 4.0, 2.2)
	if P.goatee:
		var gy := my + h * 0.10 + h * 0.34 * maxf(mo, teeth * 0.5) + 9.0
		var gt := Pencil.smooth(PackedVector2Array([
			Vector2(-mw * 0.52, gy), Vector2(0, gy - 3.0), Vector2(mw * 0.52, gy), Vector2(mw * 0.40, gy + h * 0.20), Vector2(mw * 0.14, h * 1.22),
			Vector2(0, h * 1.40), Vector2(-mw * 0.14, h * 1.22), Vector2(-mw * 0.40, gy + h * 0.20)]), 3, true)
		Pencil.part(ci, gt, 0.92, 0.8, sd + 52.0, Vector2(0, gy), ax, Vector2(-0.7, -0.7), 4.0, 2.2)
		for i in 5:
			var gx := lerpf(-mw * 0.3, mw * 0.3, float(i) / 4.0)
			Pencil.stroke(ci, Vector2(gx, gy + 4.0), Vector2(gx * 0.6, h * 1.05), 1.1, sd + 53.0 + float(i), 0.5, 0.5)
	Pencil.wash = P.skin_wash
	if P.earring:
		var er := Vector2(-(w * 1.02 + 3.0), h * 0.02 + (24.0 + 16.0 * P.ear) * 0.82)
		ci.draw_arc(er + Vector2(0, 8), 10.5, 0.0, TAU, 20, Color(0.97, 0.95, 0.9), 4.0, true)
		ci.draw_arc(er + Vector2(0, 8), 10.5, 0.0, TAU, 20, Pencil.GRAPHITE, 1.8, true)
		ci.draw_arc(er + Vector2(0, 8), 6.5, 0.0, TAU, 16, Pencil.GRAPHITE, 1.4, true)
	# ---- scars (stitched look)
	for sc in P.scars:
		var sp: Vector2 = Vector2(float(sc.p.x) * w, float(sc.p.y) * h)
		var sa: float = sc.a
		var d := Vector2(cos(sa), sin(sa)) * float(sc.len)
		Pencil.stroke(ci, sp - d, sp + d, 2.4, sd + 30.0, 0.9, 0.4)
		for i in 4:
			var tpos := sp + d * (float(i) / 1.5 - 1.0)
			Pencil.stroke(ci, tpos + Vector2(-d.y, d.x).normalized() * 5.0, tpos - Vector2(-d.y, d.x).normalized() * 5.0, 1.3, sd + 31.0 + i, 0.8, 0.2)
		Pencil.fill(ci, Pencil.ellipse(sp, float(sc.len) * 0.9, 7.0, sa, 10), 0.5, sd + 33.0, sp, ax, false, 0.3, 1.0)
	# ---- bruise overlays (coloured pencil)
	if cond != null:
		for sgn in [-1, 1]:
			var sl := "l" if sgn < 0 else "r"
			var cb := cond.region("cheek_" + sl)
			if cb > 0.04:
				Pencil.fill(ci, Pencil.ellipse(Vector2(sgn * w * 0.62, h * 0.30), w * 0.30, h * 0.22, 0.3 * sgn, 14), 0.5 + cb * 0.4, sd + 40.0 + sgn, o, ax, false, 0.25 + cb * 0.5, 1.0)
				Pencil.hatch_patch(ci, Vector2(sgn * w * 0.62, h * 0.30), Vector2(w * 0.26, h * 0.16), 0.9 * sgn, int(4 + cb * 9.0), sd + float(sgn), 1.2, 0.35 + cb * 0.4, Pencil.RED)
		var chb := cond.region("chin")
		if chb > 0.04:
			Pencil.fill(ci, Pencil.ellipse(Vector2(0, h * 0.88), w * 0.28, h * 0.12, 0.0, 12), 0.5, sd + 44.0, o, ax, false, 0.25 + chb * 0.5, 1.0)
		var nbb := cond.region("nose")
		if nbb > 0.04:
			Pencil.fill(ci, Pencil.ellipse(Vector2(1, nose_y), nw * 1.3, 14.0, 0.0, 12), 0.5, sd + 45.0, o, ax, false, 0.2 + nbb * 0.5, 1.0)
		# trickle of blood from the nose / lip when badly hurt (light, stylised)
		if nbb > 0.35 or lipb > 0.45:
			var bx := -nw * 0.4 if nbb > 0.35 else mw * 0.3
			var by0 := nose_y + 9.0 if nbb > 0.35 else my + 8.0
			Pencil.curve(ci, PackedVector2Array([Vector2(bx, by0), Vector2(bx + 1.5, by0 + 14), Vector2(bx - 1.0, by0 + 26)]), 2.6, sd + 46.0, 0.8, 0.3, Pencil.RED)
	# ---- face fatigue lines + sweat
	var sw := cond.sweat if cond != null else 0.0
	if sw > 0.05:
		for i in int(1 + sw * 5.0):
			var px := (Pencil.hash01(sd * 5.0 + float(i) * 2.1) - 0.5) * w * 1.4
			var py := -h * 0.75 + fmod(time * 28.0 * (0.6 + 0.4 * Pencil.hash01(float(i))) + float(i) * 37.0, h * 1.5)
			var drop := Pencil.ellipse(Vector2(px, py), 3.0, 5.0, 0.0, 8)
			Pencil.outline(ci, drop, 1.4, sd + float(i), 0.3, Pencil.GRAPHITE, true, false)
	Pencil.wash = prev_wash
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
