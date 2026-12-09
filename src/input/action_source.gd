class_name ActionSource
extends Node
## Base contract for ANY input module (touch, keyboard, gamepad, replay, bot):
##   * emit `game_action(action)` with a GameAction dictionary -- and nothing else;
##   * optionally accept `set_hint(hint)`: advisory, one-way info from the game ({"enabled": bool, "special_ready": bool}).
## A module never touches combat, animation, health or UI state. Remove/replace it and the game still runs.
signal game_action(action: Dictionary)

func set_hint(_hint: Dictionary) -> void:
	pass
