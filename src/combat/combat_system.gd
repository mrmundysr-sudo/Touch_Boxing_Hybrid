class_name CombatSystem
extends RefCounted
## Combat mechanics. Consumes standard GameAction dictionaries for fighter 0 (player) and 1 (opponent),
## advances time, resolves hits and emits events. It knows NOTHING about touch, rendering or audio.
##
## Inputs : submit_action(fighter_id, action) / step(dt) / set_outcome() / new_round()
## Outputs: signals below + snapshot(fighter_id) (read-only dictionary for presentation layers)

signal punch_started(fid: int, move_type: int, side: int, feint: bool)
## info: attacker, defender, move_type, side, kind ("hit"|"blocked"|"evaded"|"range"|"guard_break"|"whiff"),
##       damage, counter, opening, special, armored, stagger, hitstop
signal punch_result(info: Dictionary)
signal defended(fid: int, kind: String, dir: int)       # "dodge" | "duck" | "guard_up" | "guard_down"
signal knocked_down(fid: int, number: int, is_ko: bool)
signal got_up(fid: int)
signal special_ready(fid: int)

const T := GameAction.Type
const RANGE_MIN := 0.25
const RETREAT_DIST := 0.55
const BUFFER_WINDOW := 0.18
const DOWN_TIME := 4.0
const GETUP_TIME := 0.9
const COUNT_STEP := 0.5
const MAX_KNOCKDOWNS := 3

var fighters: Array[Fighter] = []
var distance: float = 0.0
var hitstop: float = 0.0
var locked: bool = false           # inputs disabled (intro, intermission, result)
var time: float = 0.0

var _profiles: Array = []

func _init(profile0: Dictionary = {}, profile1: Dictionary = {}) -> void:
	_profiles = [profile0 if not profile0.is_empty() else MoveSet.player_profile(),
		profile1 if not profile1.is_empty() else MoveSet.opponent_profile()]
	reset()

## Fresh fighters, same object (so signal connections survive a rematch).
func reset() -> void:
	fighters.clear()
	fighters.append(Fighter.new(_profiles[0], 0))
	fighters.append(Fighter.new(_profiles[1], 1))
	distance = 0.0
	hitstop = 0.0
	locked = false
	time = 0.0

func other(fid: int) -> Fighter:
	return fighters[1 - fid]

func snapshot(fid: int) -> Dictionary:
	return fighters[fid].snapshot()

func count_of(fid: int) -> int:
	var f := fighters[fid]
	if f.act != Fighter.Act.DOWN:
		return 0
	return mini(int(f.t / COUNT_STEP) + 1, 10)

# ------------------------------------------------------------------ input

func submit_action(fid: int, a: Dictionary) -> bool:
	var f := fighters[fid]
	var type: int = a.get("type", -1)
	var pressed: bool = a.get("pressed", true)
	if type == T.GUARD:
		f.guard_held = pressed
		if locked or f.is_incapacitated():
			return false
		if pressed and f.act == Fighter.Act.NONE:
			_begin_block(f)
		elif not pressed and f.act == Fighter.Act.BLOCK:
			f.act = Fighter.Act.NONE
			f.t = 0.0
			defended.emit(fid, "guard_down", 0)
		return true
	if type == T.STEP_BACK:
		f.retreating = pressed
		return true
	if not pressed or locked or f.is_incapacitated():
		return false
	if f.act == Fighter.Act.NONE or f.act == Fighter.Act.BLOCK:
		return _perform(f, a)
	if _can_buffer(f):
		f.buffered = a
		f.buffered_age = 0.0
		return true
	return false

func _can_buffer(f: Fighter) -> bool:
	match f.act:
		Fighter.Act.PUNCH, Fighter.Act.DODGE, Fighter.Act.DUCK:
			return f.phase == Fighter.Phase.RECOVER and f.dur[2] - f.t <= BUFFER_WINDOW
		Fighter.Act.STUN, Fighter.Act.STAGGER:
			return f.stun_dur - f.t <= 0.12
	return false

func _perform(f: Fighter, a: Dictionary) -> bool:
	match a.get("type", -1):
		T.JAB, T.HOOK, T.UPPERCUT, T.SPECIAL:
			return _start_punch(f, a)
		T.DODGE:
			return _start_defense(f, Fighter.Act.DODGE, int(a.get("side", 0)))
		T.DUCK:
			return _start_defense(f, Fighter.Act.DUCK, 0)
	return false

func _start_punch(f: Fighter, a: Dictionary) -> bool:
	var type: int = a.type
	var base: Dictionary = f.profile.moves.get(type, {})
	if base.is_empty() or f.retreating:
		return false
	if base.get("needs_charge", false) and f.special < 99.9:
		return false
	var side: int = int(a.get("side", 0))
	if side == 0:
		side = GameAction.Side.RIGHT
	var mods: Dictionary = f.profile.side_mods[side]
	var sf := clampf(f.stamina / 40.0, 0.0, 1.0)
	var tmul: float = lerpf(1.35, 1.0, sf) * mods.t
	var startup: float = base.startup * tmul * float(a.get("speed", 1.0))
	f.act = Fighter.Act.PUNCH
	f.phase = Fighter.Phase.START
	f.t = 0.0
	f.dur = [startup, base.active, base.recover * tmul]
	f.move = base
	f.move_type = type
	f.side = side
	f.power_factor = lerpf(0.55, 1.0, sf) * mods.d
	f.feint = bool(a.get("feint", false))
	f.impact_done = false
	f.buffered = {}
	f.action_serial += 1
	var cost: float = base.stamina * (0.5 if f.feint else 1.0)
	f.stamina = maxf(0.0, f.stamina - cost)
	f.since_spend = 0.0
	if base.get("needs_charge", false):
		f.special = 0.0
	f.stats.thrown += 1
	punch_started.emit(f.id, type, side, f.feint)
	return true

func _start_defense(f: Fighter, act: int, side: int) -> bool:
	if act == Fighter.Act.DODGE and side == 0:
		return false
	var d: Dictionary = f.profile.dodge if act == Fighter.Act.DODGE else f.profile.duck
	f.act = act
	f.phase = Fighter.Phase.START
	f.t = 0.0
	f.dur = [d.start, d.active, d.recover]
	f.dodge_dir = side
	f.buffered = {}
	f.action_serial += 1
	f.stamina = maxf(0.0, f.stamina - d.stamina)
	f.since_spend = 0.0
	defended.emit(f.id, "dodge" if act == Fighter.Act.DODGE else "duck", side)
	return true

func _begin_block(f: Fighter) -> void:
	f.act = Fighter.Act.BLOCK
	f.t = 0.0
	f.action_serial += 1
	defended.emit(f.id, "guard_up", 0)

# ------------------------------------------------------------------ simulation

func step(dt: float) -> void:
	if hitstop > 0.0:
		hitstop -= dt
		return
	time += dt
	for f in fighters:
		_tick(f, dt)
	var want := 0.0
	for f in fighters:
		if f.retreating and f.is_idle():
			want = RETREAT_DIST
	distance = move_toward(distance, want, (3.2 if want < distance else 2.4) * dt)

func _tick(f: Fighter, dt: float) -> void:
	f.since_spend += dt
	f.last_hit.t_since += dt
	f.armor_t = maxf(0.0, f.armor_t - dt)
	f.combo_t = maxf(0.0, f.combo_t - dt)
	if f.combo_t <= 0.0:
		f.combo_hits = 0
	if not f.buffered.is_empty():
		f.buffered_age += dt
		if f.buffered_age > 0.28:
			f.buffered = {}
	var regen_ok: bool = f.since_spend > f.profile.regen_delay
	match f.act:
		Fighter.Act.NONE:
			if regen_ok:
				_regen(f, dt, 1.0)
			if f.guard_held and not locked:
				_begin_block(f)
		Fighter.Act.BLOCK:
			f.t += dt
			f.stamina = maxf(0.0, f.stamina - f.profile.block_drain * dt)
			if regen_ok:
				_regen(f, dt, 0.5)
			if f.stamina <= 0.0:
				f.act = Fighter.Act.NONE
				f.guard_held = false
				defended.emit(f.id, "guard_down", 0)
		Fighter.Act.PUNCH, Fighter.Act.DODGE, Fighter.Act.DUCK:
			if regen_ok:
				_regen(f, dt, 0.5)
			_tick_timed(f, dt)
		Fighter.Act.STUN, Fighter.Act.STAGGER:
			f.t += dt
			if f.t >= f.stun_dur:
				_end_action(f)
		Fighter.Act.DOWN:
			f.t += dt
			if not f.ko and f.t >= DOWN_TIME:
				f.act = Fighter.Act.GETUP
				f.t = 0.0
				f.health = f.max_health * f.profile.getup_health
				f.stamina = maxf(f.stamina, f.max_stamina * 0.6)
				got_up.emit(f.id)
		Fighter.Act.GETUP:
			f.t += dt
			if f.t >= GETUP_TIME:
				f.act = Fighter.Act.NONE
				f.t = 0.0
		_:
			f.t += dt

func _regen(f: Fighter, dt: float, mult: float) -> void:
	var rate: float = f.profile.regen * (0.55 + 0.45 * f.health01()) * mult
	f.stamina = minf(f.max_stamina, f.stamina + rate * dt)

func _tick_timed(f: Fighter, dt: float) -> void:
	f.t += dt
	var guard := 0
	while guard < 4 and (f.act == Fighter.Act.PUNCH or f.act == Fighter.Act.DODGE or f.act == Fighter.Act.DUCK):
		guard += 1
		if f.phase == Fighter.Phase.START:
			if f.act == Fighter.Act.PUNCH and f.feint and f.t >= f.dur[0] * f.feint_at:
				# feint: abort the windup, brief fake recovery
				f.phase = Fighter.Phase.RECOVER
				f.t = 0.0
				f.dur = [0.0, 0.0, 0.26]
				continue
			if f.t >= f.dur[0]:
				f.t -= f.dur[0]
				f.phase = Fighter.Phase.ACTIVE
				if f.act == Fighter.Act.PUNCH and not f.feint:
					_resolve_impact(f, other(f.id))
				continue
		elif f.phase == Fighter.Phase.ACTIVE:
			if f.t >= f.dur[1]:
				f.t -= f.dur[1]
				f.phase = Fighter.Phase.RECOVER
				continue
		else:
			if f.t >= f.dur[2]:
				_end_action(f)
		break

func _end_action(f: Fighter) -> void:
	f.act = Fighter.Act.NONE
	f.phase = Fighter.Phase.START
	f.t = 0.0
	f.feint = false
	if not f.buffered.is_empty() and not locked:
		var b := f.buffered
		f.buffered = {}
		if _perform(f, b):
			return
	if f.guard_held and not locked:
		_begin_block(f)

# ------------------------------------------------------------------ hit resolution

func _evading(d: Fighter, mv: Dictionary, att_side: int) -> bool:
	if d.act == Fighter.Act.DODGE and d.phase == Fighter.Phase.ACTIVE and mv.evade_dodge:
		return att_side == 0 or d.dodge_dir == -att_side
	if d.act == Fighter.Act.DUCK and d.phase == Fighter.Phase.ACTIVE and mv.evade_duck:
		return true
	return false

func _blocking(d: Fighter) -> bool:
	return d.act == Fighter.Act.BLOCK and d.t >= d.profile.guard_raise

func _resolve_impact(a: Fighter, d: Fighter) -> void:
	var mv: Dictionary = a.move
	a.impact_done = true
	var info := {"attacker": a.id, "defender": d.id, "move_type": a.move_type, "side": a.side, "damage": 0.0,
		"kind": "whiff", "counter": false, "opening": false, "special": a.move_type == T.SPECIAL,
		"armored": false, "stagger": false, "hitstop": 0.0}
	if d.is_incapacitated():
		info.kind = "whiff"
	elif mv.reach - distance < RANGE_MIN:
		info.kind = "range"
		a.dur[2] += 0.12
	elif _evading(d, mv, a.side):
		info.kind = "evaded"
		d.stats.evades += 1
		d.special = minf(100.0, d.special + 9.0)
		a.dur[2] += 0.18                     # off-balance: the counter window
		_check_special_ready(d)
	else:
		_apply_hit(a, d, mv, info)
	if info.kind == "whiff":
		a.dur[2] += 0.10
	punch_result.emit(info)

func _apply_hit(a: Fighter, d: Fighter, mv: Dictionary, info: Dictionary) -> void:
	var raw: float = mv.damage * a.power_factor
	var d_start := d.act == Fighter.Act.PUNCH and d.phase == Fighter.Phase.START
	var d_recover := (d.act == Fighter.Act.PUNCH or d.act == Fighter.Act.DODGE or d.act == Fighter.Act.DUCK) and d.phase == Fighter.Phase.RECOVER
	var mult := 1.0
	var d_armor: float = float(d.move.get("armor", 0.0)) if d_start else 0.0
	var interrupts: bool = d_start and mv.power > d_armor and d.armor_t <= 0.0
	if interrupts:
		mult = 1.5                                   # caught in the windup: counter hit
		info.counter = true
	elif d_start:
		pass                                         # armoured windup: trade blows at normal damage
	elif d_recover:
		mult = 1.25
		info.opening = true
	elif d.stamina < 12.0 and not _blocking(d):
		mult = 1.2
	if _blocking(d):
		var cost: float = raw * 0.9
		if d.stamina >= cost:
			d.stamina -= cost
			d.since_spend = 0.0
			var dmg: float = raw * mv.block_mult
			d.health -= dmg
			info.kind = "blocked"
			info.damage = dmg
			d.stats.blocked += 1
			info.hitstop = 0.03
			d.last_hit = {"t_since": 0.0, "dir": -a.side, "power": 0.3, "kind": "blocked", "zone": 0}
			_after_damage(a, d, info, false)
			return
		# guard break
		d.stamina = 0.0
		var gb: float = raw * 0.7
		d.health -= gb
		info.kind = "guard_break"
		info.damage = gb
		info.stagger = true
		info.hitstop = 0.07
		d.act = Fighter.Act.STAGGER
		d.t = 0.0
		d.stun_dur = 0.8
		d.last_hit = {"t_since": 0.0, "dir": -a.side, "power": 1.0, "kind": "hit", "zone": 0}
		_after_damage(a, d, info, true)
		return
	d.combo_hits = d.combo_hits + 1 if d.combo_t > 0.0 else 1
	d.combo_t = 1.1
	var combo_scale := maxf(0.4, 1.0 - 0.2 * float(d.combo_hits - 1))
	var dmg2: float = raw * mult * combo_scale
	d.health -= dmg2
	d.stamina = maxf(0.0, d.stamina - dmg2 * 0.2)
	d.special = maxf(0.0, d.special - 6.0)
	a.special = minf(100.0, a.special + mv.special_gain + (6.0 if info.counter else 0.0))
	_check_special_ready(a)
	info.kind = "hit"
	info.damage = dmg2
	a.stats.hits += 1
	if info.counter:
		a.stats.counters += 1
	info.hitstop = clampf(0.035 + dmg2 * 0.004, 0.04, 0.11)
	var zone := 0
	match a.move_type:
		T.UPPERCUT: zone = 2
		T.HOOK: zone = 1
		T.SPECIAL: zone = 3
	d.last_hit = {"t_since": 0.0, "dir": -a.side, "power": clampf(dmg2 / 14.0, 0.25, 2.0), "kind": "hit", "zone": zone}
	# interrupt / stagger
	var armored: bool = not info.counter and (d_start or d.armor_t > 0.0)
	if d.armor_t > 0.0 and not d_start:
		armored = true
	if d.combo_hits >= 3 and d.armor_t <= 0.0:
		d.armor_t = 0.9                                  # combo break: shrugs off further interrupts
	if armored:
		info.armored = true
	elif d.health > 0.0:
		var big: bool = dmg2 >= 14.0 or (d.health01() < 0.2 and dmg2 >= 6.0)
		d.act = Fighter.Act.STAGGER if big else Fighter.Act.STUN
		d.t = 0.0
		d.stun_dur = float(mv.stun) * (1.3 if info.counter else 1.0) * (1.5 if big else 1.0)
		d.buffered = {}
		d.feint = false
		info.stagger = big
	_after_damage(a, d, info, true)

func _after_damage(a: Fighter, d: Fighter, info: Dictionary, counts: bool) -> void:
	a.stats.damage_dealt += maxf(info.damage, 0.0)
	hitstop = maxf(hitstop, info.hitstop)
	if d.health <= 0.0 and not d.is_incapacitated():
		_knock_down(a, d)

func _check_special_ready(f: Fighter) -> void:
	if f.special >= 100.0 and f.profile.moves.has(T.SPECIAL) and f.profile.moves[T.SPECIAL].get("needs_charge", false):
		special_ready.emit(f.id)

func _knock_down(a: Fighter, d: Fighter) -> void:
	d.knockdowns += 1
	d.health = 0.0
	d.act = Fighter.Act.DOWN
	d.t = 0.0
	d.buffered = {}
	d.ko = d.knockdowns >= MAX_KNOCKDOWNS
	a.stats.knockdowns_scored += 1
	# the standing fighter calms down
	a.act = Fighter.Act.NONE if a.act != Fighter.Act.PUNCH else a.act
	knocked_down.emit(d.id, d.knockdowns, d.ko)

# ------------------------------------------------------------------ match-level controls

func set_outcome(winner_id: int) -> void:
	var w := fighters[winner_id]
	var l := fighters[1 - winner_id]
	w.act = Fighter.Act.WIN
	w.t = 0.0
	if l.act != Fighter.Act.DOWN:
		l.act = Fighter.Act.LOSE
		l.t = 0.0

func new_round(heal_ratio: float) -> void:
	for f in fighters:
		if f.act == Fighter.Act.DOWN and f.ko:
			continue
		f.act = Fighter.Act.NONE
		f.phase = Fighter.Phase.START
		f.t = 0.0
		f.buffered = {}
		f.feint = false
		f.retreating = false
		f.stamina = f.max_stamina
		f.health = minf(f.max_health, f.health + f.max_health * heal_ratio)
	distance = 0.0
	hitstop = 0.0
