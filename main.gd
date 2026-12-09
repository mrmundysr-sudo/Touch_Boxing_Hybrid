extends Node2D
## Composition root. Builds every module and wires them together through signals:
##
##   input modules ──GameAction──▶ _on_action ──▶ MatchManager.combat.submit_action
##   OpponentAI ────GameAction──▶ combat (inside MatchManager)
##   combat events ─────────────▶ presentation (views, fx, camera, audio, haptics, hud)
##   combat snapshots ──────────▶ CharacterView (animation + visual damage/fatigue)
##
## Nothing here contains rules or drawing: swap any module by changing the lines in _ready().

const STAGE_W := 1280.0
const STAGE_H := 720.0
const FIGHTER_SCALE := 0.7     # both boxers share it, so the 1.5x size ratio is preserved
const OPP_NECK := Vector2(820, 278)
const PLY_NECK := Vector2(400, 420)

var match_mgr: MatchManager
var world: Node2D
var env: Node2D                 # EnvironmentRenderer (pencil) or HybridArena (illustrated): build(), cheer()
var illustrated: bool = true
const OPP_NECK_H := Vector2(826, 278)
const PLY_NECK_H := Vector2(392, 476)
var opp_view: CharacterView
var ply_view: CharacterView
var fx: ImpactFX
var camera := CameraRig.new()
var audio: AudioManager
var hud: HUD
var touch: ActionSource
var keys: ActionSource
var debug_bot = null           # optional object with update(dt): used by dev tools / validation only
var _real_time: float = 0.0
var _timescale: float = 1.0
var _slow_until: float = 0.0
var _paused: bool = false
var _frame_ms_accum: float = 0.0
var _frames: int = 0
var _fast_forward: int = 1
var _shots: Array = []
var _title: bool = false
static var _skip_title: bool = false
var _frame_no: int = 0

func _ready() -> void:
	GameSettings.load_settings()
	RenderingServer.set_default_clear_color(Pencil.PAPER)
	match_mgr = MatchManager.new(int(Time.get_unix_time_from_system()) % 1000)
	# --- world (camera-transformed)
	world = Node2D.new()
	add_child(world)
	illustrated = GameSettings.illustrated()
	env = HybridArena.new() if illustrated else EnvironmentRenderer.new()
	world.add_child(env)
	env.call("build")
	opp_view = CharacterView.new()
	world.add_child(opp_view)
	ply_view = CharacterView.new()
	world.add_child(ply_view)
	if illustrated:
		opp_view.setup(CharacterParams.opponent_hybrid(), false, 11)
		opp_view.position = OPP_NECK_H
		ply_view.setup(CharacterParams.player_hybrid(), false, 12)
		ply_view.position = PLY_NECK_H
	else:
		opp_view.setup(CharacterParams.opponent(), false, 11)
		opp_view.position = OPP_NECK
		opp_view.scale = Vector2.ONE * FIGHTER_SCALE
		ply_view.setup(CharacterParams.player(), true, 12)
		ply_view.opacity = 0.72
		ply_view.position = PLY_NECK
		ply_view.scale = Vector2.ONE * FIGHTER_SCALE
	ply_view.foe = opp_view
	opp_view.foe = ply_view
	fx = ImpactFX.new()
	world.add_child(fx)
	# --- audio
	audio = AudioManager.new()
	add_child(audio)
	# --- input modules (replaceable; they only emit GameActions)
	touch = TouchControls.new()
	add_child(touch)
	keys = KeyboardControls.new()
	add_child(keys)
	for src in [touch, keys]:
		src.game_action.connect(_on_action)
	# --- paper tooth + vignette (multiply), above the world and gloves, below the HUD
	var paper_layer := CanvasLayer.new()
	paper_layer.layer = 5
	add_child(paper_layer)
	var paper := ColorRect.new()
	paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = load("res://shaders/paper_overlay.gdshader")
	if illustrated:
		pm.set_shader_parameter("vignette", 0.30)      # a darker frame edge; the paper tooth keeps the drawn feel
	paper.material = pm
	paper_layer.add_child(paper)
	# --- HUD
	hud = HUD.new()
	add_child(hud)
	hud.bind(match_mgr, ply_view, opp_view)
	hud.rematch_requested.connect(_do_rematch)
	hud.settings_toggled.connect(func(open): _paused = open)
	hud.settings_changed.connect(func(): audio.apply_settings())
	hud.art_style_changed.connect(func(): _skip_title = true; get_tree().reload_current_scene())
	hud.title_dismissed.connect(func(): _title = false)
	# --- combat events -> presentation
	var c := match_mgr.combat
	c.punch_result.connect(_on_punch_result)
	c.defended.connect(_on_defended)
	c.knocked_down.connect(_on_knockdown)
	c.got_up.connect(func(_f): audio.play("tick", 0.6, 1.4))
	c.special_ready.connect(func(f): if f == 0: audio.play("special_ready", 0.7))
	match_mgr.banner.connect(_on_banner)
	match_mgr.match_finished.connect(_on_match_finished)
	audio.start_ambience()
	if OS.get_environment("TB_SPEED").is_valid_int():
		_fast_forward = clampi(int(OS.get_environment("TB_SPEED")), 1, 20)
	var bot_kind := OS.get_environment("TB_BOT")
	if bot_kind != "" and ResourceLoader.exists("res://tests/bots.gd"):   # dev/validation only; not shipped
		var bots = load("res://tests/bots.gd")
		match bot_kind:
			"skilled": debug_bot = bots.Skilled.new(match_mgr.combat, 0.3, 4, 0.1)
			"weak": debug_bot = bots.Skilled.new(match_mgr.combat, 0.75, 5, 0.55)
			"masher": debug_bot = bots.Masher.new(match_mgr.combat)
	get_viewport().size_changed.connect(_layout)
	_layout()
	# title card first (skipped for automated runs; art-style switches restart straight into the fight)
	_title = (debug_bot == null and DisplayServer.get_name() != "headless" and not _skip_title) or OS.get_environment("TB_TITLE") == "1"
	_skip_title = false
	hud.title_open = _title
	# dev/validation only: TB_WIN=2400x1080 resizes the window, TB_SHOTS="60,240" saves viewport PNGs to TB_SHOT_DIR
	if OS.get_environment("TB_WIN") != "":
		var wh := OS.get_environment("TB_WIN").split("x")
		get_window().size = Vector2i(int(wh[0]), int(wh[1]))
	for f in OS.get_environment("TB_SHOTS").split(",", false):
		_shots.append(int(f))

func _layout() -> void:
	pass

func _stage_offset() -> Vector2:
	var vs := get_viewport().get_visible_rect().size
	return Vector2((vs.x - STAGE_W) * 0.5, (vs.y - STAGE_H) * 0.5)

# ------------------------------------------------------------------ input routing

func _on_action(a: Dictionary) -> void:
	if _title:
		if a.type == GameAction.Type.REMATCH:
			_title = false
			hud.title_open = false
		return
	if a.type == GameAction.Type.REMATCH:
		if match_mgr.state == MatchManager.State.RESULT:
			_do_rematch()
		return
	if _paused or match_mgr.state == MatchManager.State.RESULT:
		return
	match_mgr.combat.submit_action(0, a)

func _do_rematch() -> void:
	match_mgr.rematch()
	ply_view.reset()
	opp_view.reset()
	hud.reset()
	hud.rebind_match(match_mgr)
	fx.clear()
	camera.reset()
	if touch.has_method("set_hint"):
		touch.set_hint({"enabled": true})
	var tc := touch as TouchControls
	if tc != null:
		tc.recognizer.reset()
	_timescale = 1.0

# ------------------------------------------------------------------ frame

var _perf: Array = []

func _perf_probe(real_dt: float) -> void:
	# dev/validation only (TB_PERF=1): frame, script and draw metrics, summarised at exit
	_perf.append([real_dt * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.OBJECT_COUNT)])

func _exit_tree() -> void:
	if _perf.size() < 30:
		return
	var n := _perf.size() - 20
	var acc := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var worst := 0.0
	for i in range(20, _perf.size()):
		for k in 7:
			acc[k] += _perf[i][k]
		worst = maxf(worst, _perf[i][1])
	if HybridRenderer.prof_n > 0:
		print("PERF hybrid fighter draw: %.3f ms per fighter per frame (%d samples)" % [float(HybridRenderer.prof_us) / HybridRenderer.prof_n / 1000.0, HybridRenderer.prof_n])
	print("PERF style=%s frames=%d frame_ms=%.2f script_ms=%.2f script_ms_max=%.2f draw_calls=%.0f primitives=%.0f static_mem_mb=%.1f tex_mem_mb=%.1f objects=%.0f" % [
		GameSettings.art_style, n, acc[0] / n, acc[1] / n, worst, acc[2] / n, acc[3] / n, acc[4] / n, acc[5] / n, acc[6] / n])

func _process(real_dt: float) -> void:
	_frame_no += 1
	if OS.get_environment("TB_PERF") == "1":
		_perf_probe(real_dt)
	if OS.get_environment("TB_PAUSE_AT") != "" and _frame_no == int(OS.get_environment("TB_PAUSE_AT")):
		hud.set_settings_open(true)          # dev/validation only: screenshot the pause menu
	if _shots.has(_frame_no):
		var img := get_viewport().get_texture().get_image()
		img.save_png(OS.get_environment("TB_SHOT_DIR").path_join("shot_%05d.png" % _frame_no))
	var dt := minf(real_dt, 0.05)
	_real_time += real_dt
	Pencil.set_time(_real_time)
	# ease slow motion back to normal (KO drama)
	if _real_time > _slow_until:
		_timescale = move_toward(_timescale, 1.0, real_dt * 1.2)
	var sdt := dt * _timescale
	if not _paused and not _title:
		for _i in _fast_forward:                        # dev/validation only (TB_SPEED); 1 in normal play
			if debug_bot != null:
				debug_bot.update(sdt)
			match_mgr.update(sdt)
	var c := match_mgr.combat
	ply_view.update_view(sdt if not _paused else 0.0, c.snapshot(0))
	opp_view.update_view(sdt if not _paused else 0.0, c.snapshot(1))
	_dizzy()
	camera.pivot = Vector2(STAGE_W * 0.5, STAGE_H * 0.5)
	camera.follow(ply_view.anim.pose.root.x * 0.16, ply_view.anim.pose.crouch * 10.0)
	var o := match_mgr.combat.fighters[1]
	camera.push_in(0.05 if (o.act == Fighter.Act.DOWN or match_mgr.state == MatchManager.State.FINISHING) else 0.0)
	camera.update(sdt)
	world.transform = Transform2D(0.0, _stage_offset()) * camera.transform
	# advise the input modules (one-way, optional)
	var enabled := not _paused and not hud.is_modal() and match_mgr.state != MatchManager.State.RESULT
	var hint := {"enabled": enabled, "special_ready": c.fighters[0].special >= 99.9 and enabled}
	touch.set_hint(hint)
	keys.set_hint(hint)

func _dizzy() -> void:
	var list: Array = []
	for i in 2:
		var f := match_mgr.combat.fighters[i]
		if f.act == Fighter.Act.STAGGER or f.act == Fighter.Act.DOWN or (i == 1 and f.act == Fighter.Act.GETUP):
			var v := opp_view if i == 1 else ply_view
			list.append({"pos": v.head_pos(), "t": _real_time})
	fx.set_dizzy(list)

# ------------------------------------------------------------------ combat events -> presentation

func _view(fid: int) -> CharacterView:
	return ply_view if fid == 0 else opp_view

func _on_punch_result(info: Dictionary) -> void:
	var att: int = info.attacker
	var dfn: int = info.defender
	var dv := _view(dfn)
	var player_hit := dfn == 0
	dv.on_hit_taken(info)
	var heavy: bool = info.special or info.damage >= 14.0
	match info.kind:
		"hit", "guard_break":
			var snd := "hit_jab"
			match info.move_type:
				GameAction.Type.HOOK: snd = "hit_hook"
				GameAction.Type.UPPERCUT: snd = "hit_upper"
			if heavy:
				snd = "hit_heavy"
			elif info.counter:
				snd = "hit_counter"
			audio.play(snd, clampf(0.55 + info.damage / 18.0, 0.5, 1.2))
			audio.play("whoosh" if not heavy else "whoosh_heavy", 0.35)
			var dir: float = -float(info.side)
			var pos := dv.head_pos() + Vector2(0, 8)
			if info.move_type == GameAction.Type.UPPERCUT:
				pos += Vector2(0, 40)
			fx.impact(pos + Vector2(-dir * 20.0, 0), clampf(info.damage / 9.0, 0.5, 2.5), dir)
			var co := pos + Vector2(0, -130)
			co.y = maxf(co.y, 210.0)
			if info.counter:
				fx.callout("COUNTER!", co, Color(0.72, 0.12, 0.1))
			elif info.special:
				fx.callout("POW!!", co, Color(0.72, 0.12, 0.1))
			camera.shake(clampf(info.damage * (0.7 if player_hit else 0.45), 1.0, 14.0), 0.18)
			if heavy:
				camera.kick_zoom(0.035, -dir * 0.004)
			hud.flash(dfn, 1.0)
			env.call("cheer", 0.12 if att == 0 else 0.05)
			if player_hit:
				Haptics.pulse(int(clampf(25.0 + info.damage * 4.0, 25.0, 140.0)), clampf(0.4 + info.damage / 25.0, 0.4, 1.0))
				if info.damage > 8.0:
					audio.crowd_react("ooh", 0.7)
			else:
				Haptics.pulse(16, 0.3)
				if heavy:
					audio.crowd_react("cheer", 0.8)
		"blocked":
			audio.play("block", 0.8)
			fx.block(dv.head_pos() + Vector2(0, 50))
			camera.shake(2.0, 0.1)
			if player_hit:
				Haptics.pulse(20, 0.35)
		"evaded":
			audio.play("whoosh_heavy" if info.special else "whoosh", 0.8, 0.9)
			var dd := dv.head_pos() + Vector2(0, 20)
			fx.swoosh(dd, signf(float(info.side)) * -1.0)
			if dfn == 0:
				var sp := dv.head_pos() + Vector2(-60, -150)
				sp.y = maxf(sp.y, 220.0)
				fx.callout("SLIP!", sp, Color(0.2, 0.45, 0.78))
				env.call("cheer", 0.08)
				Haptics.pulse(12, 0.25)
		_:
			audio.play("whoosh", 0.5)

func _on_defended(fid: int, kind: String, _dir: int) -> void:
	if kind == "dodge" or kind == "duck":
		audio.play("dodge", 0.35 if fid == 0 else 0.2)

func _on_knockdown(fid: int, number: int, is_ko: bool) -> void:
	audio.play("knockdown", 1.0)
	audio.crowd_react("roar", 1.0)
	env.call("cheer", 1.0)
	camera.shake(16.0, 0.4)
	camera.kick_zoom(0.06)
	var v := _view(fid)
	fx.dust(v.head_pos() + Vector2(120.0 if fid == 1 else 0.0, 340.0 if fid == 1 else 260.0), 1.3)
	Haptics.pulse(200 if fid == 0 else 90, 1.0)
	if is_ko:
		_timescale = 0.3
		_slow_until = _real_time + 0.9

func _on_banner(main_text: String, _sub: String, _secs: float) -> void:
	if main_text.begins_with("ROUND") and not main_text.ends_with("OVER"):
		audio.play("bell", 0.8, 1.0, 0.0)
	elif main_text == "TIME!":
		audio.play("bell", 0.8, 1.0, 0.0)
	elif main_text == "FIGHT!":
		audio.crowd_react("cheer", 0.6)

func _on_match_finished(result: Dictionary) -> void:
	audio.crowd_react("roar" if result.get("winner", -1) == 0 else "ooh", 1.0)
	touch.set_hint({"enabled": false})
