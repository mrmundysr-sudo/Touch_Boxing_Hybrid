class_name GameAction
extends RefCounted
## The standardized action vocabulary. EVERY input source (touch, keyboard, the opponent AI,
## test bots) speaks this and nothing else. A game action is a plain Dictionary:
##   { "type": GameAction.Type, "side": GameAction.Side, "pressed": bool }
## Optional keys (AI / bots only): "speed" (windup multiplier), "feint" (bool).
## `side` is SCREEN-SPACE: LEFT = the glove on the left of the screen.
## `pressed` only matters for hold-type actions (GUARD, STEP_BACK); one-shot actions are always pressed=true.

enum Type { JAB, HOOK, UPPERCUT, SPECIAL, DODGE, DUCK, GUARD, STEP_BACK, REMATCH }
enum Side { LEFT = -1, NONE = 0, RIGHT = 1 }

static func make(type: int, side: int = Side.NONE, pressed: bool = true) -> Dictionary:
	return {"type": type, "side": side, "pressed": pressed}

static func type_name(type: int) -> String:
	return str(Type.keys()[type]) if type >= 0 and type < Type.size() else "?"

static func is_punch(type: int) -> bool:
	return type == Type.JAB or type == Type.HOOK or type == Type.UPPERCUT or type == Type.SPECIAL
