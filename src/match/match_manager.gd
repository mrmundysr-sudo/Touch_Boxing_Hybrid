class_name MatchManager
extends RefCounted
## Owns the fight's rules: rounds, clock, knockdown counts, KO / decision, rematch.
## Drives CombatSystem.locked and the opponent AI; presentation listens to its signals.

signal state_changed(state: int)
signal banner(main_text: String, sub_text: String, seconds: float)
signal count_changed(fid: int, n: int)
signal round_started(n: int)
signal match_finished(result: Dictionary)   # {winner: int(-1 draw), method: "KO"|"DECISION"|"DRAW"}
signal rematch_started

enum State { INTRO, FIGHT, COUNT, BREAK, FINISHING, RESULT }

const ROUNDS := 3
const ROUND_TIME := 90.0
const INTRO_TIME := 2.4
const BREAK_TIME := 3.2
const FINISH_TIME := 2.6

var combat: CombatSystem
var ai: OpponentAI
var state: int = State.INTRO
var round_no: int = 1
var clock: float = ROUND_TIME
var state_t: float = 0.0
var result: Dictionary = {}
var count_fid: int = -1
var last_count: int = 0
var fight_banner_shown := false
var seed_value: int = 7
var ai_enabled := true

func _init(seed_val: int = 7) -> void:
	seed_value = seed_val
	_build()

func _build() -> void:
	combat = CombatSystem.new()
	ai = OpponentAI.new(combat, seed_value)
	combat.knocked_down.connect(_on_knockdown)
	combat.got_up.connect(_on_got_up)
	start_match()

func start_match() -> void:
	round_no = 1
	clock = ROUND_TIME
	result = {}
	_enter(State.INTRO)
	combat.locked = true
	banner.emit("ROUND %d" % round_no, "", 1.5)
	round_started.emit(round_no)

func rematch() -> void:
	seed_value += 1
	combat.reset()
	ai.rng.seed = seed_value
	ai.reset()
	ai.clock = 0.0
	ai.last_was_special = false
	start_match()
	rematch_started.emit()

func _enter(s: int) -> void:
	state = s
	state_t = 0.0
	fight_banner_shown = false
	state_changed.emit(s)

func update(dt: float) -> void:
	state_t += dt
	match state:
		State.INTRO:
			combat.step(dt)
			if not fight_banner_shown and state_t >= 1.5:
				fight_banner_shown = true
				banner.emit("FIGHT!", "", 0.8)
			if state_t >= INTRO_TIME:
				combat.locked = false
				ai.reset()
				_enter(State.FIGHT)
		State.FIGHT:
			clock = maxf(0.0, clock - dt)
			if ai_enabled:
				ai.update(dt)
			combat.step(dt)
			if clock <= 0.0 and state == State.FIGHT:
				_end_round()
		State.COUNT:
			combat.step(dt)
			var n := combat.count_of(count_fid)
			if n != last_count and n > 0:
				last_count = n
				count_changed.emit(count_fid, n)
			var downed := combat.fighters[count_fid]
			if downed.act == Fighter.Act.NONE and state_t > 1.0:   # fully back on their feet
				combat.locked = false
				ai.reset()
				_enter(State.FIGHT)
		State.BREAK:
			combat.step(dt)
			if state_t >= BREAK_TIME:
				round_no += 1
				clock = ROUND_TIME
				combat.new_round(0.12)
				ai.reset()
				combat.locked = true
				_enter(State.INTRO)
				banner.emit("ROUND %d" % round_no, "", 1.5)
				round_started.emit(round_no)
		State.FINISHING:
			combat.step(dt)
			if state_t >= FINISH_TIME:
				_enter(State.RESULT)
				match_finished.emit(result)
		State.RESULT:
			combat.step(dt)

func _on_knockdown(fid: int, number: int, is_ko: bool) -> void:
	combat.locked = true
	var f := combat.fighters[fid]
	if is_ko:
		var winner := 1 - fid
		result = {"winner": winner, "method": "KO", "round": round_no, "knockdowns": number}
		combat.set_outcome(winner)
		_enter(State.FINISHING)
		banner.emit("K.O.!", "", 2.4)
		return
	count_fid = fid
	last_count = 0
	_enter(State.COUNT)
	banner.emit("KNOCKDOWN!", "", 1.2)

func _on_got_up(_fid: int) -> void:
	pass   # presentation listens to combat.got_up directly; the COUNT state resumes play when they are upright

func _end_round() -> void:
	combat.locked = true
	for f in combat.fighters:
		if f.act == Fighter.Act.PUNCH or f.act == Fighter.Act.DODGE or f.act == Fighter.Act.DUCK:
			f.act = Fighter.Act.NONE
	if round_no >= ROUNDS:
		var w := _decision()
		result = {"winner": w, "method": "DECISION" if w >= 0 else "DRAW", "round": round_no}
		if w >= 0:
			combat.set_outcome(w)
		banner.emit("TIME!", "", 2.0)
		_enter(State.FINISHING)
	else:
		banner.emit("ROUND %d OVER" % round_no, "", 2.4)
		_enter(State.BREAK)

func score(fid: int) -> float:
	var f := combat.fighters[fid]
	return f.stats.damage_dealt / combat.fighters[1 - fid].max_health + f.stats.knockdowns_scored * 0.5

func _decision() -> int:
	var a := score(0)
	var b := score(1)
	if absf(a - b) < 0.03:
		return -1
	return 0 if a > b else 1
