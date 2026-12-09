class_name Bots
extends RefCounted
## Simulated players for balance / fairness validation. They only use public snapshots + submit_action.

const T := GameAction.Type
const S := GameAction.Side

## Skilled: reacts to the telegraph after `reaction` seconds with the correct defence, then counters.
class Skilled extends RefCounted:
	var combat: CombatSystem
	var rng := RandomNumberGenerator.new()
	var reaction := 0.28
	var seen_serial := -1
	var pending: Array = []          # [{at, action}]
	var clock := 0.0
	var next_attack := 0.0
	var counter_open_until := 0.0
	var skill_mistake := 0.0         # chance to fumble a defence
	var use_special := true
	func _init(c: CombatSystem, react := 0.28, seed_v := 3, mistake := 0.0) -> void:
		combat = c
		reaction = react
		rng.seed = seed_v
		skill_mistake = mistake
	func update(dt: float) -> void:
		clock += dt
		var me := combat.fighters[0]
		var foe := combat.fighters[1]
		if combat.locked or me.is_incapacitated():
			pending.clear()
			return
		# observe a new enemy punch
		if foe.act == Fighter.Act.PUNCH and foe.phase == Fighter.Phase.START and foe.action_serial != seen_serial:
			seen_serial = foe.action_serial
			var d := _defence_for(foe)
			if d.size() > 0 and rng.randf() >= skill_mistake:
				pending.append({"at": clock + reaction + rng.randf_range(0.0, 0.05), "a": d, "serial": foe.action_serial})
		if foe.action_serial != seen_serial and foe.act != Fighter.Act.PUNCH:
			seen_serial = foe.action_serial
		# fire due reactions
		for p in pending.duplicate():
			if clock >= p.at:
				combat.submit_action(0, p.a)
				pending.erase(p)
		# counters: punish recoveries / stuns
		if me.is_idle() and pending.is_empty():
			if foe.act == Fighter.Act.PUNCH and foe.phase == Fighter.Phase.RECOVER:
				_attack(me, foe, true)
			elif foe.act == Fighter.Act.STUN or foe.act == Fighter.Act.STAGGER:
				_attack(me, foe, true)
			elif (foe.act == Fighter.Act.NONE or (foe.act == Fighter.Act.BLOCK and rng.randf() < 0.5)) and clock >= next_attack:
				_attack(me, foe, false)
	func _defence_for(foe: Fighter) -> Dictionary:
		match foe.move_type:
			T.JAB, T.UPPERCUT, T.SPECIAL:
				return GameAction.make(T.DODGE, -foe.side)
			T.HOOK:
				return GameAction.make(T.DUCK)
		return {}
	func _attack(me: Fighter, foe: Fighter, window: bool) -> void:
		if me.special >= 99.9 and use_special and (window or foe.act == Fighter.Act.STUN):
			combat.submit_action(0, GameAction.make(T.SPECIAL, S.RIGHT))
			return
		var r := rng.randf()
		var type := T.JAB
		if window:
			type = T.HOOK if r < 0.4 else (T.UPPERCUT if r < 0.6 else T.JAB)
		var side := S.LEFT if rng.randf() < 0.5 else S.RIGHT
		combat.submit_action(0, GameAction.make(type, side))
		next_attack = clock + rng.randf_range(0.5, 1.1)

## Mashes random punches as fast as possible.
class Masher extends RefCounted:
	var combat: CombatSystem
	var rng := RandomNumberGenerator.new()
	var acc := 0.0
	func _init(c: CombatSystem, seed_v := 5) -> void:
		combat = c
		rng.seed = seed_v
	func update(dt: float) -> void:
		acc += dt
		if acc >= 0.11:
			acc = 0.0
			var type: int = [T.JAB, T.JAB, T.HOOK, T.UPPERCUT][rng.randi() % 4]
			combat.submit_action(0, GameAction.make(type, S.LEFT if rng.randf() < 0.5 else S.RIGHT))

## Holds guard forever.
class Turtle extends RefCounted:
	var combat: CombatSystem
	var started := false
	func _init(c: CombatSystem) -> void:
		combat = c
	func update(_dt: float) -> void:
		if not started or not combat.fighters[0].guard_held:
			started = true
			combat.submit_action(0, GameAction.make(T.GUARD, 0, true))

## Does nothing.
class Idle extends RefCounted:
	func _init(_c: CombatSystem = null) -> void:
		pass
	func update(_dt: float) -> void:
		pass
