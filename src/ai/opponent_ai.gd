class_name OpponentAI
extends RefCounted
## "Bruno Blade" brain. Sees only what a human could see (the opponent's snapshot) and talks to
## combat through the same submit_action(GameAction) door the player uses.
##
## Personality (all tunable in `cfg`):
##  * patterns of jabs / hooks / uppercuts, an occasional feint, and one telegraphed haymaker
##  * keeps a guard up part of the time, and READS repeated punches (3 of the same type) and defends the 4th
##  * gets angrier (shorter gaps, more haymakers) as health drops
##  * rests with hands up when tired; shakes off hits before retaliating (never an instant unavoidable reply)

const T := GameAction.Type
const S := GameAction.Side

var rng := RandomNumberGenerator.new()
var combat: CombatSystem
var me: int = 1
var foe: int = 0
var cfg: Dictionary = {
	"idle_min": 0.55, "idle_max": 1.25,       # pause between attack sequences
	"gap_min": 0.06, "gap_max": 0.16,       # pause between punches of a combination
	"chain_windup": 0.78,                   # later punches in a combo wind up faster ...
	"min_windup": 0.36,                     # ... but never faster than this (always reactable)
	"read_chance": 0.8, "reflex_chance": 0.07,
	"feint_chance": 0.16,
	"shake_off": 0.55,                      # seconds of "dazed" after being hit before attacking
	"tired_below": 18.0, "rested_above": 46.0,
	"flurry_count": 4, "flurry_window": 2.3,   # this many punches inside the window = a flurry: cover up
}
var timer: float = 1.4
var seq: Array = []
var gap: float = 0.0
var history: Array = []                     # [{type, at}]
var seen_serial: int = -1
var stance_guard: bool = false
var stance_t: float = 1.0
var plan_until: float = 0.0
var plan_kind: String = ""
var resting: bool = false
var last_was_special: bool = false
var clock: float = 0.0
var counter_pending: bool = false

func _init(c: CombatSystem, seed_value: int = 7) -> void:
	combat = c
	rng.seed = seed_value
	combat.punch_result.connect(_on_result)

func _on_result(info: Dictionary) -> void:
	if info.defender == me and info.kind == "blocked" and rng.randf() < 0.45 and plan_kind in ["", "block"]:
		counter_pending = true               # punish a blocked punch with a heavy reply
		timer = minf(timer, 0.25)
		plan_kind = ""
		_end_plan_soft()

func _end_plan_soft() -> void:
	plan_kind = ""

func reset() -> void:
	timer = 1.4
	seq.clear()
	history.clear()
	seen_serial = -1
	plan_kind = ""
	resting = false
	stance_guard = false
	counter_pending = false

func update(dt: float) -> void:
	var m := combat.fighters[me]
	var p := combat.fighters[foe]
	clock += dt
	if combat.locked or m.is_incapacitated() or p.is_incapacitated():
		seq.clear()
		_set_guard(false)
		_set_retreat(false)
		return
	_observe(m, p)
	if m.act == Fighter.Act.STUN or m.act == Fighter.Act.STAGGER:
		seq.clear()
		timer = maxf(timer, cfg.shake_off + (0.4 if m.act == Fighter.Act.STAGGER else 0.0))
		return
	# plan expiry
	if plan_kind != "" and clock >= plan_until:
		_end_plan()
	# fatigue: rest with hands up until recovered
	var pressured: bool = history.size() > 0 and clock - history.back().at < 1.2
	if not resting and m.stamina < cfg.tired_below and seq.is_empty() and not pressured:
		resting = true
	if resting and m.stamina >= cfg.rested_above:
		resting = false
		timer = maxf(timer, 0.5)
	if resting:
		_set_guard(false)           # hands drop, chest heaves: a visible opening
		return
	if m.act == Fighter.Act.PUNCH or m.act == Fighter.Act.DODGE or m.act == Fighter.Act.DUCK:
		return
	# chained punches
	if not seq.is_empty():
		gap -= dt
		if gap <= 0.0 and m.is_idle():
			_launch_next(m)
		return
	if plan_kind == "block":
		_set_guard(true)
	elif plan_kind == "" :
		_idle_stance(dt)
	timer -= dt * (1.7 if (p.stamina < 20.0 or p.act == Fighter.Act.PUNCH and p.phase == Fighter.Phase.RECOVER) else 1.0)
	if timer <= 0.0 and plan_kind in ["", "block"] and not p.is_incapacitated():
		_choose_pattern(m, p)

func _idle_stance(dt: float) -> void:
	stance_t -= dt
	if stance_t <= 0.0:
		stance_guard = not stance_guard
		stance_t = rng.randf_range(1.0, 2.2) if stance_guard else rng.randf_range(0.4, 0.9)
	_set_guard(stance_guard)

func _set_guard(on: bool) -> void:
	var m := combat.fighters[me]
	if m.guard_held != on:
		combat.submit_action(me, GameAction.make(T.GUARD, 0, on))

func _set_retreat(on: bool) -> void:
	var m := combat.fighters[me]
	if m.retreating != on:
		combat.submit_action(me, GameAction.make(T.STEP_BACK, 0, on))

func _end_plan() -> void:
	plan_kind = ""
	_set_retreat(false)
	stance_guard = false
	stance_t = 0.4

# ----------------------------------------------------------------- reading the player

func _observe(m: Fighter, p: Fighter) -> void:
	if p.act == Fighter.Act.PUNCH and p.action_serial != seen_serial and not p.feint:
		seen_serial = p.action_serial
		history.append({"type": p.move_type, "at": clock})
		if history.size() > 8:
			history.pop_front()
		_react_to_punch(m, p)
		_check_flurry(m)
	elif p.action_serial != seen_serial and p.act != Fighter.Act.PUNCH:
		seen_serial = p.action_serial

func _check_flurry(m: Fighter) -> void:
	var n := 0
	for h in history:
		if clock - h.at < cfg.flurry_window:
			n += 1
	if n >= cfg.flurry_count and plan_kind == "" and m.is_idle() and seq.is_empty():
		_set_guard(true)
		plan_kind = "block"
		plan_until = clock + 1.3
		counter_pending = true

func _recent_pattern() -> int:
	if history.size() < 3:
		return -1
	var a: Dictionary = history[history.size() - 1]
	var b: Dictionary = history[history.size() - 2]
	var c: Dictionary = history[history.size() - 3]
	if a.type == b.type and b.type == c.type and clock - c.at < 7.0:
		return a.type
	return -1

func _react_to_punch(m: Fighter, p: Fighter) -> void:
	if not seq.is_empty() or m.act == Fighter.Act.PUNCH or m.act == Fighter.Act.DODGE or m.act == Fighter.Act.DUCK:
		return
	var read := _recent_pattern()
	var type: int = p.move_type
	var defend := false
	if read == type and rng.randf() < cfg.read_chance:
		defend = true
	elif rng.randf() < cfg.reflex_chance:
		defend = true
	if not defend:
		return
	history.clear()
	match type:
		T.JAB:
			_set_guard(true)
			plan_kind = "block"
			plan_until = clock + 1.1
			counter_pending = true
		T.HOOK:
			if m.is_idle():
				combat.submit_action(me, GameAction.make(T.DUCK))
			counter_pending = true
		T.UPPERCUT:
			_set_retreat(true)
			plan_kind = "retreat"
			plan_until = clock + 0.9
		T.SPECIAL:
			if m.is_idle():
				combat.submit_action(me, GameAction.make(T.DODGE, -p.side if p.side != 0 else S.LEFT))

# ----------------------------------------------------------------- attacking

func _choose_pattern(m: Fighter, p: Fighter) -> void:
	_set_guard(false)
	var enrage := 1.0 - m.health01()
	var s := m.stamina
	var cands: Array = []   # [weight, [codes]]
	cands.append([3.0, ["J"]])
	cands.append([3.0, ["J", "J"]])
	cands.append([3.0, ["J", "H"]])
	cands.append([2.5, ["H"]])
	cands.append([1.8, ["U"]])
	if s > 38.0:
		cands.append([2.0, ["J", "J", "U"]])
		cands.append([2.0, ["H", "H"]])
		cands.append([1.2, ["J", "H", "U"]])
		cands.append([1.4, ["fH", "J"]])
		cands.append([1.0, ["fJ", "H"]])
	var hay_w := 2.2 + enrage * 2.5
	if p.guard_held:
		hay_w += 2.0
	if s > 40.0 and not last_was_special:
		cands.append([hay_w, ["S"]])
	if p.act == Fighter.Act.BLOCK or p.guard_held:       # turtle breaker: hooks/uppercuts go round the guard
		cands.append([2.5, ["H", "U"]])
	if counter_pending:
		cands = [[1.0, ["H"]], [1.0, ["J", "H"]]]
		counter_pending = false
	var total := 0.0
	for c in cands:
		total += c[0]
	var r := rng.randf() * total
	var pick: Array = cands[0][1]
	for c in cands:
		r -= c[0]
		if r <= 0.0:
			pick = c[1]
			break
	var side := S.LEFT if rng.randf() < 0.5 else S.RIGHT
	seq.clear()
	var idx := 0
	for code in pick:
		var feint: bool = code.begins_with("f")
		var ch: String = code.right(1) if feint else code
		var type := T.JAB
		match ch:
			"H": type = T.HOOK
			"U": type = T.UPPERCUT
			"S": type = T.SPECIAL
		seq.append({"type": type, "side": side, "feint": feint, "idx": idx})
		side = -side
		idx += 1
	last_was_special = pick == ["S"]
	gap = 0.0
	var gaps_scale := 1.0 - 0.3 * enrage
	timer = rng.randf_range(cfg.idle_min, cfg.idle_max) * gaps_scale

func _launch_next(m: Fighter) -> void:
	var a: Dictionary = seq.pop_front()
	var base: Dictionary = m.profile.moves[a.type]
	var speed := 1.0
	if a.idx > 0:
		speed = maxf(cfg.chain_windup, cfg.min_windup / base.startup)
	if a.type == T.SPECIAL:
		speed = 1.0
	var act := GameAction.make(a.type, a.side)
	act["speed"] = minf(speed, 1.0)
	act["feint"] = a.feint
	_set_guard(false)
	combat.submit_action(me, act)
	gap = rng.randf_range(cfg.gap_min, cfg.gap_max)
