extends Node2D
## Dev preview of animator output. env: PREV_WEAR, PREV_FAT, PREV_ACT (idle|jab|hook|upper|special|opp_jab|opp_hook|opp_upper|opp_hay|block|duck|dodge|stun|down), PREV_T
var opp: CharacterView
var ply: CharacterView
var combat := CombatSystem.new()
func _ready() -> void:
	var wear := float(OS.get_environment("PREV_WEAR")) if OS.get_environment("PREV_WEAR") != "" else 0.0
	var fat := float(OS.get_environment("PREV_FAT")) if OS.get_environment("PREV_FAT") != "" else 0.0
	opp = CharacterView.new()
	add_child(opp)
	opp.setup(CharacterParams.opponent(), false, 2)
	opp.position = Vector2(800, 270)
	ply = CharacterView.new()
	add_child(ply)
	ply.setup(CharacterParams.player(), true, 3)
	ply.opacity = 0.72
	ply.position = Vector2(400, 395)
	opp.foe = ply
	ply.foe = opp
	combat.fighters[0].health = 100.0 * (1.0 - wear)
	combat.fighters[0].stamina = 100.0 * (1.0 - fat)
	combat.fighters[1].health = 300.0 * (1.0 - wear)
	combat.fighters[1].stamina = 100.0 * (1.0 - fat)
	for i in 300:
		ply.cond.update(0.05, 1.0 - wear, 1.0 - fat)
		opp.cond.update(0.05, 1.0 - wear, 1.0 - fat)
	var T := GameAction.Type
	var a := OS.get_environment("PREV_ACT")
	var tm := float(OS.get_environment("PREV_T")) if OS.get_environment("PREV_T") != "" else 0.3
	combat.fighters[0].special = 100.0
	match a:
		"jab": combat.submit_action(0, GameAction.make(T.JAB, -1))
		"hook": combat.submit_action(0, GameAction.make(T.HOOK, 1))
		"upper": combat.submit_action(0, GameAction.make(T.UPPERCUT, -1))
		"special": combat.submit_action(0, GameAction.make(T.SPECIAL, 1))
		"opp_jab": combat.submit_action(1, GameAction.make(T.JAB, -1))
		"opp_hook": combat.submit_action(1, GameAction.make(T.HOOK, 1))
		"opp_upper": combat.submit_action(1, GameAction.make(T.UPPERCUT, -1))
		"opp_hay": combat.submit_action(1, GameAction.make(T.SPECIAL, 1))
		"block": combat.submit_action(0, GameAction.make(T.GUARD, 0, true)); combat.submit_action(1, GameAction.make(T.GUARD, 0, true))
		"duck": combat.submit_action(0, GameAction.make(T.DUCK))
		"dodge": combat.submit_action(0, GameAction.make(T.DODGE, 1)); combat.submit_action(1, GameAction.make(T.DODGE, -1))
		"down":
			combat.fighters[1].act = Fighter.Act.DOWN
			combat.fighters[0].act = Fighter.Act.DOWN
	var t := 0.0
	while t < tm:
		combat.step(1.0 / 60.0)
		t += 1.0 / 60.0
		for i in 2:
			(ply if i == 0 else opp).update_view(1.0 / 60.0, combat.snapshot(i))
		Pencil.set_time(t)
func _process(dt: float) -> void:
	Pencil.set_time(Time.get_ticks_msec() / 1000.0)
	ply.update_view(dt, combat.snapshot(0))
	opp.update_view(dt, combat.snapshot(1))
func _draw() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Pencil.PAPER)
