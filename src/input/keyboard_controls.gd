class_name KeyboardControls
extends ActionSource
## Development / desktop input. Emits the same GameActions as touch.
##   Left glove : A jab, Q hook, Z uppercut      Right glove: D jab, E hook, C uppercut
##   Dodge      : Left / Right arrows            Duck: Down arrow
##   Block      : hold Space (or S)              Special (needs charge): Up arrow or W
##   Rematch    : R or Enter
const T := GameAction.Type
var enabled := true

func set_hint(h: Dictionary) -> void:
	if h.has("enabled"):
		enabled = h.enabled

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if k.echo:
		return
	var code := k.physical_keycode
	if code == KEY_R or code == KEY_ENTER or code == KEY_KP_ENTER:
		if k.pressed:
			game_action.emit(GameAction.make(T.REMATCH))
		return
	if code == KEY_SPACE or code == KEY_S:
		if enabled or not k.pressed:
			game_action.emit(GameAction.make(T.GUARD, 0, k.pressed))
		return
	if not k.pressed or not enabled:
		return
	match code:
		KEY_A: _fire(T.JAB, -1)
		KEY_D: _fire(T.JAB, 1)
		KEY_Q: _fire(T.HOOK, -1)
		KEY_E: _fire(T.HOOK, 1)
		KEY_Z: _fire(T.UPPERCUT, -1)
		KEY_C: _fire(T.UPPERCUT, 1)
		KEY_LEFT: _fire(T.DODGE, -1)
		KEY_RIGHT: _fire(T.DODGE, 1)
		KEY_DOWN: _fire(T.DUCK, 0)
		KEY_UP, KEY_W: _fire(T.SPECIAL, 1)

func _fire(type: int, side: int) -> void:
	game_action.emit(GameAction.make(type, side))
