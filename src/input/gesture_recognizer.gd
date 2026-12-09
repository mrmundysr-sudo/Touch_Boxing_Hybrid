class_name GestureRecognizer
extends RefCounted
## Pure-logic multi-touch gesture recogniser (no nodes, no drawing) -> unit-testable headless.
##
## Mapping (provisional, see docs/CONTROLS.md):
##   tap glove                      -> JAB            (fires on release)
##   swipe inward from glove        -> HOOK           (fires as soon as the swipe is recognised)
##   swipe upward from glove        -> UPPERCUT
##   swipe left/right off-glove     -> DODGE (screen direction)
##   swipe down off-glove           -> DUCK
##   hold both gloves               -> GUARD pressed / released
##   swipe up while both held       -> SPECIAL

signal action(a: Dictionary)

const SWIPE_MIN := 44.0
const TAP_MAX_TIME := 0.30
const TAP_MAX_MOVE := 28.0
const GUARD_HOLD := 0.13

var left_center := Vector2(130, 590)
var right_center := Vector2(1150, 590)
var button_radius := 125.0
var enabled := true
var guard_active := false
var _touches: Dictionary = {}

func reset() -> void:
	if guard_active:
		action.emit(GameAction.make(GameAction.Type.GUARD, 0, false))
	guard_active = false
	_touches.clear()

func glove_at(p: Vector2) -> int:
	if p.distance_to(left_center) <= button_radius:
		return -1
	if p.distance_to(right_center) <= button_radius:
		return 1
	return 0

func is_down(glove: int) -> bool:
	for k in _touches:
		if _touches[k].glove == glove:
			return true
	return false

func touch_down(idx: int, pos: Vector2, t: float) -> void:
	if not enabled:
		return
	_touches[idx] = {"start": pos, "pos": pos, "t0": t, "glove": glove_at(pos), "fired": false}

func touch_move(idx: int, pos: Vector2, _t: float) -> void:
	if not enabled or not _touches.has(idx):
		return
	var tc: Dictionary = _touches[idx]
	tc.pos = pos
	# a finger consumed by the block may still swipe up for the special (once)
	if tc.fired and not (tc.get("guard", false) and not tc.get("special", false)):
		return
	var d: Vector2 = pos - tc.start
	if d.length() < SWIPE_MIN:
		return
	var g: int = tc.glove
	if g != 0:
		if d.y < 0.0 and absf(d.y) > absf(d.x) * 0.9:
			tc.fired = true
			if guard_active or (is_down(-g)):
				_fire(GameAction.Type.SPECIAL, GameAction.Side.RIGHT)
				for k in _touches:
					_touches[k].fired = true
					_touches[k].special = true
			else:
				_fire(GameAction.Type.UPPERCUT, g)
		elif d.x * float(g) < 0.0 and absf(d.x) > absf(d.y) * 0.6:      # toward the middle of the screen
			tc.fired = true
			_fire(GameAction.Type.HOOK, g)
		# outward / downward drags from a glove are ignored
	else:
		if absf(d.x) > absf(d.y):
			tc.fired = true
			_fire(GameAction.Type.DODGE, GameAction.Side.RIGHT if d.x > 0.0 else GameAction.Side.LEFT)
		elif d.y > 0.0:
			tc.fired = true
			_fire(GameAction.Type.DUCK, 0)

func touch_up(idx: int, pos: Vector2, t: float) -> void:
	if not _touches.has(idx):
		return
	var tc: Dictionary = _touches[idx]
	_touches.erase(idx)
	if guard_active and tc.glove != 0:
		guard_active = false
		action.emit(GameAction.make(GameAction.Type.GUARD, 0, false))
		for k in _touches:
			_touches[k].fired = true            # the remaining finger must not turn into a jab
		return
	if not enabled or tc.fired or tc.glove == 0:
		return
	var moved: float = (pos - tc.start).length()
	if moved <= TAP_MAX_MOVE and (t - tc.t0) <= TAP_MAX_TIME:
		_fire(GameAction.Type.JAB, tc.glove)

## Call every frame: detects the two-glove hold.
func tick(t: float) -> void:
	if not enabled or guard_active:
		return
	var l: Dictionary = {}
	var r: Dictionary = {}
	for k in _touches:
		var tc: Dictionary = _touches[k]
		if tc.fired:
			continue
		if tc.glove == -1 and l.is_empty():
			l = tc
		elif tc.glove == 1 and r.is_empty():
			r = tc
	if l.is_empty() or r.is_empty():
		return
	var later: float = maxf(l.t0, r.t0)
	if t - later >= GUARD_HOLD:
		guard_active = true
		l.fired = true
		r.fired = true
		l.guard = true
		r.guard = true
		action.emit(GameAction.make(GameAction.Type.GUARD, 0, true))

func _fire(type: int, side: int) -> void:
	action.emit(GameAction.make(type, side))
