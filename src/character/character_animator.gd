class_name CharacterAnimator
extends RefCounted
## Procedural animation: combat snapshot (+ VisualCondition) -> CharacterPose. No keyframes, no assets.
## Reads ONLY the snapshot dictionary from Fighter.snapshot(); it can never change combat state.
##
## Telegraph design (what the player must read):
##   jab        glove pulls back a little, head ducks, eyes narrow
##   hook       whole torso winds away from the target, glove loops out wide
##   uppercut   shoulder dips and the glove drops low before scooping up
##   haymaker   glove raised overhead, body leans back, mouth opens in a roar, shaking
##   feint      the same windup, aborted halfway with a smirk

const T := GameAction.Type
const A := Fighter.Act
const PH := Fighter.Phase

var P: CharacterParams
var cond: VisualCondition
var pose: CharacterPose = CharacterPose.new()
var seed_phase: float = 0.0

# set by the view every frame (character-local pixel space, relative to the neck base)
var aim_head: Vector2 = Vector2(-200, 0)
var aim_body: Vector2 = Vector2(-200, 100)
var foe_dir: float = -1.0                 # which way the opponent is (x sign), for looking / leaning

var _t: float = 0.0
var _rec := Vector2.ZERO
var _rec_v := Vector2.ZERO
var _head := Vector2.ZERO
var _head_v := Vector2.ZERO
var _lean_r: float = 0.0
var _lean_v: float = 0.0
var _dodge: float = 0.0
var _crouch: float = 0.0
var _fall: float = 0.0
var _block: float = 0.0
var _prev_since: float = 99.0
var _serial: int = -1
var _latched_head := Vector2.ZERO
var _latched_body := Vector2.ZERO
var _gl_pos: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _gl_scale: Array[float] = [1.0, 1.0]
var _bow: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _stun_env: float = 0.0
var _win_t: float = 0.0
var _kick_flash: float = 0.0

func _init(params: CharacterParams, condition: VisualCondition) -> void:
	P = params
	cond = condition
	seed_phase = P.seed_v * 10.0
	_gl_pos = [P.guard_l, P.guard_r]
	_bow = [P.guard_bow_l, P.guard_bow_r]
	pose.glove_pos = [P.guard_l, P.guard_r]
	pose.expr = FaceRenderer.neutral()

func reset() -> void:
	_rec = Vector2.ZERO
	_rec_v = Vector2.ZERO
	_head = Vector2.ZERO
	_head_v = Vector2.ZERO
	_lean_r = 0.0
	_lean_v = 0.0
	_dodge = 0.0
	_crouch = 0.0
	_fall = 0.0
	_block = 0.0
	_stun_env = 0.0
	_serial = -1
	_gl_pos = [P.guard_l, P.guard_r]
	_bow = [P.guard_bow_l, P.guard_bow_r]
	_gl_scale = [1.0, 1.0]

# ------------------------------------------------------------------ helpers

static func ease_out(x: float) -> float:
	var u := clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - u, 3.0)

static func ease_in(x: float) -> float:
	var u := clampf(x, 0.0, 1.0)
	return u * u * u

static func ease_io(x: float) -> float:
	var u := clampf(x, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)

func _track(cur: float, target: float, rate: float, dt: float) -> float:
	return lerpf(cur, target, 1.0 - exp(-rate * dt))

## Called by the view when this fighter was hit (also detected automatically from the snapshot).
func kick(dir: float, power: float, zone: int) -> void:
	var p := clampf(power, 0.2, 2.0)
	_rec_v += Vector2(dir * p * 340.0, -p * 70.0)
	_head_v += Vector2(dir * p * 760.0, -p * 220.0 + (200.0 * p if zone == 2 else 0.0) * -1.0)
	_lean_v += dir * p * 5.0
	_kick_flash = 1.0

# ------------------------------------------------------------------ main

func update(dt: float, s: Dictionary, foe: Dictionary) -> CharacterPose:
	_t += dt
	var act: int = s.act
	var front := P.front
	var fat := cond.fatigue
	var wear := cond.wear
	var struggle := cond.struggling
	# --- detect a new hit from the snapshot
	var since: float = s.last_hit.t_since
	if since < _prev_since - 0.0005 and since < 0.1 and s.last_hit.kind != "":
		var dirx: float = float(s.last_hit.dir)
		if s.last_hit.kind == "blocked":
			kick(dirx * 0.4, 0.4 * float(s.last_hit.power) + 0.2, 0)
		else:
			kick(dirx, float(s.last_hit.power), int(s.last_hit.zone))
	_prev_since = since
	# new action -> latch the aim point (punches go where the target WAS: dodging works visibly)
	if s.serial != _serial:
		_serial = s.serial
		_latched_head = aim_head
		_latched_body = aim_body
	# --- springs
	var k := 190.0
	var c := 17.0
	_rec_v += (-k * _rec - c * _rec_v) * dt
	_rec += _rec_v * dt
	_head_v += (-230.0 * _head - 15.0 * _head_v) * dt
	_head += _head_v * dt
	_lean_v += (-160.0 * _lean_r - 14.0 * _lean_v) * dt
	_lean_r += _lean_v * dt
	_kick_flash = maxf(0.0, _kick_flash - dt * 4.0)

	# --- idle motion: breathing, footwork, weight shift (damped by fatigue, replaced by stagger near defeat)
	var bph := cond.breath_phase
	var breath := sin(bph)
	var bounce_amp := lerpf(6.0, 1.5, fat)
	var step_rate := lerpf(4.4, 2.4, fat)
	var bob := absf(sin(_t * step_rate + seed_phase)) * bounce_amp
	var sway := sin(_t * 1.7 + seed_phase) * lerpf(10.0, 4.0, fat) + sin(_t * 3.1) * 3.0
	var unsteady := sin(_t * 2.3 + seed_phase) * sin(_t * 1.1) * (struggle * 34.0 + fat * fat * 12.0)
	var root := Vector2(sway + unsteady, -bob + fat * 14.0 + wear * 8.0)
	var lean := sin(_t * 1.3 + seed_phase) * 0.012 + struggle * sin(_t * 2.0 + 1.0) * 0.07
	var twist := sin(_t * 1.5 + seed_phase) * 0.08
	var crouch_t := 0.0
	var dodge_t := 0.0
	var block_t := 0.0
	var fall_t := 0.0
	var head_off := Vector2(0, fat * 12.0 + wear * 6.0)
	var head_tilt := sin(_t * 0.9) * 0.015 + fat * 0.05
	var shoulder_drop := fat * 22.0 + wear * 8.0
	var droop := Vector2(0, fat * 44.0 + struggle * 16.0 + wear * 12.0)          # gloves sag
	var gl: Array[Vector2] = [P.guard_l + droop + Vector2(-fat * 6.0, 0), P.guard_r + droop + Vector2(fat * 6.0, 0)]
	var gs: Array[float] = [1.0, 1.0]
	var bow: Array[Vector2] = [P.guard_bow_l * (1.0 + fat * 0.2), P.guard_bow_r * (1.0 + fat * 0.2)]
	# nervous guard fidget so the fighter is alive even when idle
	gl[0] += Vector2(sin(_t * 2.6 + seed_phase) * 4.0, cos(_t * 3.1) * 3.0 + breath * 2.0)
	gl[1] += Vector2(cos(_t * 2.2 + seed_phase) * 4.0, sin(_t * 2.9) * 3.0 - breath * 2.0)

	var punching := act == A.PUNCH
	var expr := _base_expression(s)
	var phase: int = s.phase
	var tt: float = s.t
	var dur: Array = s.dur

	match act:
		A.BLOCK:
			var up := clampf(tt / 0.12, 0.0, 1.0)
			block_t = up
		A.DODGE:
			dodge_t = float(s.dodge_dir) * (1.0 if phase != PH.RECOVER else 0.0)
			if phase == PH.RECOVER:
				dodge_t = float(s.dodge_dir) * (1.0 - ease_io(tt / maxf(dur[2], 0.01)))
			block_t = 0.35
		A.DUCK:
			crouch_t = 1.0 if phase != PH.RECOVER else 1.0 - ease_io(tt / maxf(dur[2], 0.01))
			block_t = 0.5
		A.PUNCH:
			_apply_punch(s, gl, gs, bow, expr)
		A.STUN, A.STAGGER:
			var env := 1.0 - clampf(tt / maxf(float(s.stun_dur), 0.01), 0.0, 1.0)
			_stun_env = env
			expr["squint"] = 1.0 if tt < 0.28 else 0.6
			expr["mouth"] = 0.7
			expr["teeth"] = 0.4
			expr["brow"] = -0.5
			expr["brow_up"] = 0.4
			if act == A.STAGGER:
				lean += sin(_t * 9.0) * 0.16 * env
				root.x += sin(_t * 7.0) * 26.0 * env
				for i in 2:
					gl[i] += Vector2(0, 70.0 * env)
		A.DOWN:
			fall_t = 1.0
		A.GETUP:
			fall_t = 1.0 - ease_io(tt / CombatSystem.GETUP_TIME)
		A.WIN:
			_win_t += dt
		A.LOSE:
			fall_t = 0.0
	if act != A.WIN:
		_win_t = 0.0

	# smooth the defensive blends
	_dodge = _track(_dodge, dodge_t, 22.0, dt)
	_crouch = _track(_crouch, crouch_t, 20.0, dt)
	_block = _track(_block, block_t, 18.0, dt)
	if fall_t > _fall:
		_fall = _track(_fall, fall_t, 6.0, dt)
		_fall = minf(1.0, _fall + dt * 0.9)
	else:
		_fall = _track(_fall, fall_t, 5.0, dt)

	# --- block pose: gloves in front of the face
	if _block > 0.01:
		var bl := Vector2(-52.0, -92.0) if not front else Vector2(-50.0, -34.0)
		var br := Vector2(52.0, -92.0) if not front else Vector2(50.0, -34.0)
		if not front:
			bl = Vector2(-58.0, -128.0)
			br = Vector2(58.0, -128.0)
		var kk := _block if act == A.BLOCK else _block * 0.0
		gl[0] = gl[0].lerp(bl + droop * 0.3, kk)
		gl[1] = gl[1].lerp(br + droop * 0.3, kk)
		bow[0] = bow[0].lerp(Vector2(-60.0, 70.0), kk)
		bow[1] = bow[1].lerp(Vector2(60.0, 70.0), kk)
		head_off += Vector2(0, 8.0 * kk)
		if act == A.BLOCK:
			expr["curve"] = -0.7
			expr["teeth"] = 0.35
			expr["eye"] = 0.5
	# duck: gloves rise protectively
	if _crouch > 0.05:
		gl[0] += Vector2(30, -26) * _crouch
		gl[1] += Vector2(-30, -26) * _crouch

	# --- dodge lean
	root.x += _dodge * (96.0 if not front else 64.0)
	lean += _dodge * 0.20 * (1.0 if front else 1.0)
	twist += _dodge * 0.5
	head_off.x += _dodge * 26.0

	# --- hit recoil
	root += _rec * 0.5
	head_off += _head * 0.35
	lean += _lean_r * 0.12
	head_tilt += _head.x * 0.0012

	# --- knockdown / getup / lose / win
	if _fall > 0.001:
		var f := _fall
		if front:
			var away := -foe_dir                       # fall backwards, away from the opponent
			lean += 1.25 * f * away
			root += Vector2(away * 150.0 * f, 250.0 * f)
		else:
			lean += 0.4 * f
			root += Vector2(30.0 * f, 460.0 * f)
		head_off += Vector2(0, 30.0 * f)
		for i in 2:
			gl[i] = gl[i].lerp(Vector2(gl[i].x * 1.7, gl[i].y + 140.0), f)
		expr["squint"] = maxf(float(expr["squint"]), f)
		expr["mouth"] = maxf(float(expr["mouth"]), 0.5 * f)
	if act == A.LOSE:
		for i in 2:
			gl[i] += Vector2(0, 90.0)
		shoulder_drop += 40.0
		head_off += Vector2(0, 40.0)
		expr["squint"] = 0.7
		expr["curve"] = -1.0
		expr["brow"] = -0.8
	if act == A.WIN:
		var pump := sin(_win_t * 9.0)
		gl[0] = Vector2(-170.0, -250.0 - pump * 22.0) if front else Vector2(-150.0, -260.0 - pump * 22.0)
		gl[1] = Vector2(170.0, -250.0 + pump * 22.0) if front else Vector2(150.0, -260.0 + pump * 22.0)
		bow[0] = Vector2(-70.0, 40.0)
		bow[1] = Vector2(70.0, 40.0)
		root.y += -absf(pump) * 18.0
		expr["curve"] = 1.0
		expr["mouth"] = 0.7
		expr["teeth"] = 0.5
		expr["eye"] = 0.9
		expr["brow"] = -0.1
		expr["brow_up"] = 0.5

	# --- gloves: critically damped tracking so every transition is fluid
	var gr := 36.0
	for i in 2:
		var target_pos: Vector2 = gl[i]
		var rate := gr if punching else 20.0
		if punching and int(s.side) == (-1 if i == 0 else 1):
			rate = 120.0                   # the punching hand follows its path tightly
		_gl_pos[i] = _gl_pos[i].lerp(target_pos, 1.0 - exp(-rate * dt))
		_gl_scale[i] = lerpf(_gl_scale[i], gs[i], 1.0 - exp(-rate * dt))
		_bow[i] = _bow[i].lerp(bow[i], 1.0 - exp(-24.0 * dt))

	# --- write the pose
	pose.root = root
	pose.lean = lean
	pose.twist = twist
	pose.crouch = _crouch
	pose.head_off = head_off
	pose.head_tilt = head_tilt
	pose.breath = breath
	pose.shoulder_drop = shoulder_drop
	pose.glove_pos = [_gl_pos[0], _gl_pos[1]]
	pose.glove_scale = [_gl_scale[0], _gl_scale[1]]
	pose.elbow_bow = [_bow[0], _bow[1]]
	pose.fall = _fall
	# panting / fatigue / distress on the face
	_finish_expression(expr, s, breath)
	pose.expr = expr
	apply_body(pose)
	return pose

# ------------------------------------------------------------------ punches

## extension curve: 0 guard, <0 pulled back (anticipation), 1 fully extended
static func extension(s: Dictionary, split: float, pull: float) -> float:
	var phase: int = s.phase
	var tt: float = s.t
	var dur: Array = s.dur
	if phase == PH.START:
		var lim: float = dur[0] * (s.feint_at if s.feint else 1.0)
		var u := clampf(tt / maxf(dur[0], 0.001), 0.0, 1.0)
		if s.feint:
			return -pull * ease_out(minf(u / maxf(s.feint_at, 0.01), 1.0)) * 0.9
		if u < split:
			return -pull * ease_io(u / split)
		return lerpf(-pull, 1.0, ease_in((u - split) / maxf(1.0 - split, 0.01)))
	if phase == PH.ACTIVE:
		return 1.0
	# recover: from wherever we were back to guard
	var r := clampf(tt / maxf(dur[2], 0.01), 0.0, 1.0)
	if s.feint:
		return -pull * 0.9 * (1.0 - ease_io(r))
	return 1.0 - ease_io(r)

func _apply_punch(s: Dictionary, gl: Array[Vector2], gs: Array[float], bow: Array[Vector2], expr: Dictionary) -> void:
	var front := P.front
	var type: int = s.move_type
	var side: int = s.side
	var hi := 0 if side < 0 else 1
	var guard: Vector2 = gl[hi]
	var fast := not front
	var split := 0.30 if fast else 0.70
	var pull := 38.0 if fast else 56.0
	match type:
		T.HOOK:
			pull = 60.0 if fast else 92.0
			split = 0.40 if fast else 0.72
		T.UPPERCUT:
			pull = 55.0 if fast else 84.0
			split = 0.40 if fast else 0.74
		T.SPECIAL:
			pull = 90.0 if fast else 130.0
			split = 0.55 if fast else 0.82
	var e := extension(s, split, pull / 100.0)
	var out := float(side)                       # screen direction of this glove
	var tgt_h := _latched_head
	var tgt_b := _latched_body
	var far_scale := 0.58 if not front else 1.85
	var pos := guard
	var lean := 0.0
	var twist := 0.0
	var tgt := tgt_h
	match type:
		T.JAB:
			tgt = tgt_h + Vector2(out * -10.0, 6.0)
			if e < 0.0:
				pos = guard + (guard - tgt).normalized() * (-e) * 100.0 * 0.5
				pos.y -= e * 14.0 * (1.0 if front else -1.0) * 0.0
			else:
				pos = guard.lerp(tgt, e)
		T.HOOK:
			tgt = tgt_h + Vector2(out * 26.0, 14.0)
			if e < 0.0:
				pos = guard + Vector2(out * (-e) * 150.0, (-e) * 40.0) * (1.0 if fast else 0.9)
			else:
				var wide := guard + Vector2(out * 130.0, 20.0)
				pos = wide.lerp(tgt, ease_out(e))
				pos += Vector2(0, -1) * sin(e * PI) * 40.0
				if e >= 0.99:
					pos = tgt
		T.UPPERCUT:
			tgt = tgt_h + Vector2(out * 6.0, 52.0)
			if e < 0.0:
				pos = guard + Vector2(out * 14.0, -e * 190.0 + 10.0)
			else:
				var low := guard + Vector2(out * 14.0, 150.0)
				pos = low.lerp(tgt, ease_out(e))
				pos.x += out * sin(e * PI) * 24.0
		T.SPECIAL:
			tgt = tgt_h + Vector2(out * 6.0, 0.0)
			if front:
				if e < 0.0:
					pos = guard + Vector2(out * (-e) * 70.0, e * 420.0)           # arm swings overhead
				else:
					var top := guard + Vector2(out * 70.0, -300.0)
					pos = top.lerp(tgt, ease_in(e) * 0.2 + ease_out(e) * 0.8)
					pos.x += out * sin(e * PI) * 60.0
			else:
				if e < 0.0:
					pos = guard + Vector2(out * (-e) * 220.0, -e * 160.0)
				else:
					var back := guard + Vector2(out * 220.0, 160.0)
					pos = back.lerp(tgt, ease_out(e))
					pos += Vector2(out * 30.0, -1.0) * sin(e * PI) * 90.0
	gl[hi] = pos
	gs[hi] = lerpf(1.0, far_scale if type != T.SPECIAL else far_scale * 1.1, clampf(e, 0.0, 1.0))
	bow[hi] = bow[hi].lerp(Vector2(out * 30.0, 30.0), clampf(e, 0.0, 1.0))
	if e < 0.0:
		gs[hi] = 1.0 + (-e) * (0.12 if front else -0.05)
	# off-hand protects the face
	var oi := 1 - hi
	gl[oi] += Vector2(-out * 18.0, -10.0) * clampf(absf(e), 0.0, 1.0)
	# body language: windup coil, drive, head, expression
	var drive := clampf(e, -1.0, 1.0)
	_punch_body(type, out, drive, e, front)
	# facial telegraph
	var wind := clampf(-e, 0.0, 1.0)
	var u := clampf(s.t / maxf(s.dur[0], 0.001), 0.0, 1.0) if s.phase == PH.START else 1.0
	if front:
		match type:
			T.JAB:
				expr["eye"] = 0.85
				expr["brow"] = 0.9
				expr["teeth"] = 0.3 + 0.4 * u
				expr["mouth"] = 0.15
			T.HOOK:
				expr["eye"] = 0.9
				expr["brow"] = 1.0
				expr["teeth"] = 0.6 + 0.3 * u
				expr["mouth"] = 0.25 + 0.25 * u
			T.UPPERCUT:
				expr["eye"] = 0.9
				expr["brow"] = 1.0
				expr["teeth"] = 0.5
				expr["mouth"] = 0.3
				expr["look"] = Vector2(0, 0.8)
			T.SPECIAL:
				expr["eye"] = 1.0
				expr["brow"] = 1.0
				expr["teeth"] = 1.0
				expr["mouth"] = 0.5 + 0.5 * u
				expr["brow_up"] = 0.3
		if s.feint and s.phase == PH.RECOVER:
			expr["curve"] = 1.0
			expr["teeth"] = 0.5
			expr["brow"] = -0.2
			expr["brow_up"] = 0.6
	else:
		expr["brow"] = 0.9
		expr["teeth"] = 0.5
		expr["mouth"] = 0.3
	if s.phase != PH.START:
		expr["mouth"] = maxf(float(expr["mouth"]), 0.35)

var _body_lean: float = 0.0
var _body_twist: float = 0.0
var _body_shift := Vector2.ZERO

func _punch_body(type: int, out: float, drive: float, e: float, front: bool) -> void:
	var amt := clampf(e, -1.0, 1.0)
	var coil := clampf(-e, 0.0, 1.0)
	var strike := clampf(e, 0.0, 1.0)
	var l := 0.0
	var tw := 0.0
	var sh := Vector2.ZERO
	match type:
		T.JAB:
			tw = out * (strike * 0.5 - coil * 0.25)
			l = out * (strike * 0.04 - coil * 0.03)
			sh = Vector2(-foe_dir * -1.0, 0) * 0.0
			sh.y = coil * 6.0
		T.HOOK:
			tw = out * (strike * 0.9 - coil * 0.8)
			l = out * (strike * 0.12 - coil * 0.12)
			sh.x = out * (-coil * 18.0 + strike * 22.0)
		T.UPPERCUT:
			tw = out * (strike * 0.5 - coil * 0.5)
			l = out * (-strike * 0.10 + coil * 0.16)
			sh.y = coil * 40.0 - strike * 24.0
		T.SPECIAL:
			if front:
				l = -coil * 0.18 * -1.0 + strike * 0.22 * -1.0
				l = coil * 0.22 - strike * 0.28
				sh.y = -coil * 26.0 + strike * 40.0
				sh.x = coil * 6.0 * sin(_t * 70.0)          # shaking with effort before the swing
			else:
				tw = out * (strike * 1.0 - coil * 1.0)
				l = out * (strike * 0.18 - coil * 0.22)
				sh.y = coil * 30.0
	_body_lean = l
	_body_twist = tw
	_body_shift = sh

# the punch-body deltas are folded in here after _apply_punch has been evaluated
func apply_body(p: CharacterPose) -> void:
	p.lean += _body_lean
	p.twist += _body_twist
	p.root += _body_shift
	_body_lean = 0.0
	_body_twist = 0.0
	_body_shift = Vector2.ZERO

# ------------------------------------------------------------------ expressions

func _base_expression(s: Dictionary) -> Dictionary:
	var e := FaceRenderer.neutral()
	if P.front:
		e["brow"] = 0.75
		e["eye"] = 0.62
		e["curve"] = -0.35
		e["teeth"] = 0.45
		e["look"] = Vector2(foe_dir * 0.6, 0.2)
	else:
		e["brow"] = 0.5
		e["eye"] = 0.85
		e["curve"] = 0.05
		e["look"] = Vector2(0.4, 0.0)
	return e

func _finish_expression(e: Dictionary, s: Dictionary, breath: float) -> void:
	var dis := cond.distress
	var exh := cond.exhaustion
	# distress: worried brows, grimace, pained mouth
	e["brow"] = lerpf(float(e["brow"]), -0.45, dis * 0.7)
	e["curve"] = float(e["curve"]) - dis * 0.5
	e["teeth"] = maxf(float(e["teeth"]), dis * 0.3)
	e["brow_up"] = maxf(float(e["brow_up"]), dis * 0.25)
	# exhaustion: heavy lids and an open, panting mouth that pulses with the breath
	e["lid"] = float(e.get("lid", 0.0)) + exh * 0.8
	e["mouth"] = float(e["mouth"]) + exh * (0.28 + 0.22 * maxf(0.0, breath))
	e["eye"] = float(e["eye"]) * (1.0 - exh * 0.25)
	if _kick_flash > 0.0:
		e["squint"] = maxf(float(e["squint"]), _kick_flash)
