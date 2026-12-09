extends SceneTree
## Balance probe:  godot --headless -s tools/balance.gd -- <bot> <reaction> <mistake> <n>
const DT := 1.0 / 60.0
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var bot_name: String = a[0] if a.size() > 0 else "masher"
	var reaction: float = float(a[1]) if a.size() > 1 else 0.3
	var mistake: float = float(a[2]) if a.size() > 2 else 0.04
	var n: int = int(a[3]) if a.size() > 3 else 8
	var wins := 0
	var tt := 0.0
	var ko := 0
	for s in n:
		var m := MatchManager.new(200 + s)
		var bot
		match bot_name:
			"skilled": bot = Bots.Skilled.new(m.combat, reaction, s + 1, mistake)
			"masher": bot = Bots.Masher.new(m.combat, s + 1)
			"turtle": bot = Bots.Turtle.new(m.combat)
			_: bot = Bots.Idle.new()
		var t := 0.0
		var res := {}
		m.match_finished.connect(func(r): res.merge(r))
		while t < 700.0 and m.state != MatchManager.State.RESULT:
			bot.update(DT)
			m.update(DT)
			t += DT
		var f0 := m.combat.fighters[0]
		var f1 := m.combat.fighters[1]
		if res.get("winner", -2) == 0: wins += 1
		if res.get("method", "") == "KO": ko += 1
		tt += t
		print("  seed %d: %s round=%d t=%.0fs  hp %.0f/%.0f  kd %d/%d  dealt %.0f/%.0f  hits %d/%d  evades %d  thrown %d/%d" % [s, str(res), m.round_no, t, f0.health, f1.health, f0.knockdowns, f1.knockdowns, f0.stats.damage_dealt, f1.stats.damage_dealt, f0.stats.hits, f1.stats.hits, f0.stats.evades, f0.stats.thrown, f1.stats.thrown])
	print("%s: wins %d/%d  KO %d  avg %.0fs" % [bot_name, wins, n, ko, tt / n])
	quit()
