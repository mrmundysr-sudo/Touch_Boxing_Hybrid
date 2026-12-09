class_name CameraRig
extends RefCounted
## Restrained camera: gentle sway, subtle follow of the player's dodges, impact shake and punch-in,
## a slow push-in on knockdowns. Produces a Transform2D for the "world" node (the HUD is unaffected).
## Inputs : shake(), kick_zoom(), set_focus() ; update(dt)  Outputs: `transform`

var transform: Transform2D = Transform2D.IDENTITY
var pivot: Vector2 = Vector2(640.0, 360.0)
var _t: float = 0.0
var _shake: float = 0.0
var _shake_t: float = 0.0
var _zoom_kick: float = 0.0
var _focus := Vector2.ZERO          # smoothed follow offset
var _follow_target := Vector2.ZERO
var _push: float = 0.0              # slow dramatic push-in
var _push_target: float = 0.0
var _tilt_kick: float = 0.0
var _off_kick := Vector2.ZERO

func reset() -> void:
	_shake = 0.0
	_zoom_kick = 0.0
	_push = 0.0
	_push_target = 0.0
	_focus = Vector2.ZERO

func shake(amount: float, seconds: float = 0.25) -> void:
	_shake = maxf(_shake, amount)
	_shake_t = maxf(_shake_t, seconds)

func kick_zoom(amount: float, tilt: float = 0.0, off: Vector2 = Vector2.ZERO) -> void:
	_zoom_kick = maxf(_zoom_kick, amount)
	_tilt_kick = tilt
	_off_kick = off

func follow(x_offset: float, y_offset: float) -> void:
	_follow_target = Vector2(x_offset, y_offset)

func push_in(amount: float) -> void:
	_push_target = amount

func update(dt: float) -> void:
	_t += dt
	_shake_t = maxf(0.0, _shake_t - dt)
	if _shake_t <= 0.0:
		_shake = move_toward(_shake, 0.0, dt * 40.0)
	_zoom_kick = move_toward(_zoom_kick, 0.0, dt * 0.35)
	_tilt_kick = move_toward(_tilt_kick, 0.0, dt * 0.2)
	_off_kick = _off_kick.move_toward(Vector2.ZERO, dt * 60.0)
	_focus = _focus.lerp(_follow_target, 1.0 - exp(-4.0 * dt))
	_push = lerpf(_push, _push_target, 1.0 - exp(-1.6 * dt))
	var sway := Vector2(sin(_t * 0.7) * 3.0, cos(_t * 0.9) * 2.2)
	var rot := sin(_t * 0.5) * 0.0025
	var n := Vector2(sin(_t * 91.0), cos(_t * 77.0)) * _shake
	var zoom := 1.0 + _zoom_kick + _push
	var off := sway + n + _focus + _off_kick
	var s := Transform2D(Vector2(zoom, 0), Vector2(0, zoom), Vector2.ZERO)
	var r := Transform2D(rot + _tilt_kick, Vector2.ZERO)
	transform = Transform2D(0.0, pivot + off) * r * s * Transform2D(0.0, -pivot)
