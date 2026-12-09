class_name CharacterView
extends Node2D
## Presentation glue for ONE fighter: owns the VisualCondition, CharacterAnimator and CharacterRenderer.
## Fed with read-only snapshots (Fighter.snapshot()) and combat events. Has adjustable opacity so the
## foreground boxer can be semi-transparent (rendered as a group so overlapping limbs don't double-darken).

var params: CharacterParams
var cond: VisualCondition
var anim: CharacterAnimator
var renderer: CharacterRenderer
var foe: CharacterView
var _group: CanvasGroup
var _opacity: float = 1.0
var _time: float = 0.0
var base_pos: Vector2 = Vector2.ZERO

var opacity: float:
	get: return _opacity
	set(v):
		_opacity = clampf(v, 0.05, 1.0)
		if _group != null:
			# self_modulate fades the composited group only. (modulate would be inherited into every child
			# vertex colour, where the pencil shader reads alpha < 1 as "ink-only overlay" and drops the fills.)
			_group.self_modulate.a = _opacity

func setup(p: CharacterParams, use_group: bool, seed_v: int = 1) -> void:
	params = p
	cond = VisualCondition.new(seed_v)
	renderer = HybridRenderer.new() if p.style == "hybrid" else CharacterRenderer.new()
	renderer.params = p
	renderer.cond = cond
	renderer.scale = Vector2(p.scale, p.scale)
	if use_group:
		_group = CanvasGroup.new()
		_group.fit_margin = 40.0
		add_child(_group)
		_group.add_child(renderer)
	else:
		add_child(renderer)
	anim = CharacterAnimator.new(p, cond)
	renderer.pose = anim.pose
	opacity = _opacity

func reset() -> void:
	cond.reset()
	anim.reset()

## neck base in this view's parent space
func neck_pos() -> Vector2:
	return position + renderer.position

func head_pos() -> Vector2:
	# renderer._head is in renderer-local (unscaled) space after the solve
	return position + renderer.position + renderer._head * params.scale

func update_view(dt: float, snap: Dictionary) -> void:
	_time += dt
	renderer.time = _time
	cond.update(dt, snap.health01, snap.stamina01)
	var foe_snap_dummy := {}
	if foe != null:
		var hp := foe.head_pos() - neck_pos()
		anim.aim_head = hp / params.scale
		anim.aim_body = (hp + Vector2(0, 150.0 * foe.params.scale)) / params.scale
		anim.foe_dir = signf(hp.x) if absf(hp.x) > 1.0 else -1.0
	anim.update(dt, snap, foe_snap_dummy)
	if renderer is HybridRenderer:
		(renderer as HybridRenderer).snap = snap

## combat said we were hit (for localized bruises). info comes from CombatSystem.punch_result.
func on_hit_taken(info: Dictionary) -> void:
	if info.kind == "hit" or info.kind == "guard_break":
		var zone := 0
		match info.move_type:
			GameAction.Type.HOOK: zone = 1
			GameAction.Type.UPPERCUT: zone = 2
			GameAction.Type.SPECIAL: zone = 3
		cond.register_hit(zone, int(info.side), clampf(info.damage / 10.0, 0.3, 2.5), params.front)
		if renderer is HybridRenderer:
			(renderer as HybridRenderer).hit(clampf(info.damage / 12.0, 0.3, 1.0))
