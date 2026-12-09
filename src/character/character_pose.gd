class_name CharacterPose
extends RefCounted
## The interface between ANIMATION and RENDERING: a plain bag of pose numbers.
## Positions are in the character's own pixel space (origin = base of the neck, before params.scale).

var root: Vector2 = Vector2.ZERO          # whole-body offset (dodges, bob, falling)
var lean: float = 0.0                     # torso rotation about the waist (radians, +clockwise)
var twist: float = 0.0                    # -1..1 shoulder yaw
var crouch: float = 0.0                   # 0..1 duck
var head_off: Vector2 = Vector2.ZERO
var head_tilt: float = 0.0
var breath: float = 0.0                   # -1..1 current chest expansion
var shoulder_drop: float = 0.0            # px the shoulders sag
var glove_pos: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]    # [left, right] relative to neck base
var glove_scale: Array[float] = [1.0, 1.0]
var glove_roll: Array[float] = [0.0, 0.0]
var elbow_bow: Array[Vector2] = [Vector2(-20.0, 80.0), Vector2(20.0, 80.0)]   # elbow = midpoint(shoulder, glove) + bow
var body_scale: float = 1.0
var fall: float = 0.0                     # 0 standing .. 1 on the canvas
var expr: Dictionary = {}
