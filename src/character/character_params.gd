class_name CharacterParams
extends RefCounted
## Everything that makes a fighter LOOK different. The renderer, rig and animator read only these numbers,
## so a new fighter is a new factory function here (no rendering code changes).
## Dimensions are in pixels at scale 1.0, origin = base of the neck, +y is down.

var id: String = ""
var display_name: String = ""
var front: bool = true               # true = faces the camera, false = seen from behind
var scale: float = 1.0

# --- skeleton / silhouette
var shoulder_w: float = 300.0         # distance between shoulder joints
var chest_w: float = 270.0
var waist_w: float = 200.0
var torso_h: float = 260.0            # neck base -> waist
var hip_w: float = 230.0
var neck_w: float = 90.0
var neck_h: float = 30.0
var head_w: float = 140.0
var head_h: float = 160.0
var upper_arm: float = 150.0
var fore_arm: float = 135.0
var arm_r: float = 40.0
var forearm_r: float = 34.0
var glove_r: float = 58.0
var deltoid_r: float = 60.0
var thigh_r: float = 62.0
var muscle: float = 0.7               # 0..1 definition of pecs/abs/delts
var belly: float = 0.2                # 0..1
var guard_l: Vector2 = Vector2(-150.0, -60.0)   # rest position of the left (screen) glove relative to neck base
var guard_r: Vector2 = Vector2(150.0, -60.0)

# --- face
var jaw: float = 0.7                  # 0 narrow .. 1 square
var brow: float = 0.7
var cheek: float = 0.5
var nose: float = 0.5
var ear: float = 0.6
var eye_gap: float = 0.3
var eye_size: float = 0.5
var hair: String = "bald"             # "bald" | "spiky" | "mohawk"
var moustache: bool = false
var goatee: bool = false
var earring: bool = false
var scowl: float = 0.0                # permanent angry brow (added to the expression)
var scars: Array = []
var guard_bow_l: Vector2 = Vector2(-20.0, 80.0)
var guard_bow_r: Vector2 = Vector2(20.0, 80.0)                 # [{"p": Vector2 (fraction of head), "a": angle, "len": px}]

# --- look
var skin_tone: float = 0.16           # base hatching density of skin
var shade_k: float = 0.6              # strength of form shadow
var trunks_tone: float = 0.62
var trunk_stripe: bool = false        # pale side stripe on the trunks
var band_tone: float = 0.12
var tattoos: bool = false             # tribal blades on shoulders/chest + skull on one deltoid
var wraps: bool = false               # hand wraps under the gloves
var glove_tone: float = 0.42
var seed_v: float = 0.31
# --- colour (watercolour washes under the pencil; indices are Pencil.W_*)
var skin_wash: int = 1
var trunks_wash: int = 3
var band_wash: int = 0
var stripe_wash: int = 0
var glove_wash: int = 5
var cuff_wash: int = 0
var hair_wash: int = 14
# --- illustrated (hybrid) rig. Empty = pencil renderer. Units: rig px = torso-texture px * torso_k.
var style: String = "pencil"
var hy: Dictionary = {}
var fall_lean: float = 1.25                       # knockdown: torso rotation (front view) and body travel
var fall_root: Vector2 = Vector2(150.0, 250.0)
var block_l: Vector2 = Vector2(-50.0, -34.0)     # glove targets while blocking (relative to the neck base)
var block_r: Vector2 = Vector2(50.0, -34.0)
var line_w: float = 2.4

static func opponent() -> CharacterParams:
	var p := CharacterParams.new()
	p.id = "bruno"
	p.display_name = "BRUNO BLADE"
	p.front = true
	p.scale = 1.5
	p.shoulder_w = 304.0
	p.chest_w = 312.0
	p.waist_w = 218.0
	p.torso_h = 135.0
	p.hip_w = 250.0
	p.neck_w = 128.0
	p.neck_h = 16.0
	p.head_w = 126.0
	p.head_h = 118.0
	p.upper_arm = 120.0
	p.fore_arm = 110.0
	p.arm_r = 56.0
	p.forearm_r = 42.0
	p.glove_r = 58.0
	p.deltoid_r = 84.0
	p.thigh_r = 70.0
	p.muscle = 1.0
	p.belly = 0.1
	p.guard_l = Vector2(-104.0, -22.0)
	p.guard_r = Vector2(98.0, 34.0)
	p.guard_bow_l = Vector2(-30.0, 88.0)
	p.guard_bow_r = Vector2(34.0, 84.0)
	p.line_w = 1.9
	p.shade_k = 0.85
	p.jaw = 0.9
	p.brow = 1.0
	p.cheek = 0.6
	p.nose = 0.8
	p.ear = 0.7
	p.eye_gap = 0.4
	p.eye_size = 0.3
	p.hair = "mohawk"
	p.moustache = true
	p.goatee = true
	p.earring = true
	p.scowl = 0.35
	p.tattoos = true
	p.wraps = true
	p.trunk_stripe = true
	p.band_tone = 0.78
	p.scars = [{"p": Vector2(-0.46, -0.30), "a": 1.95, "len": 22.0}, {"p": Vector2(0.62, 0.30), "a": -0.7, "len": 10.0}]
	p.skin_tone = 0.30
	p.trunks_tone = 0.40
	p.glove_tone = 0.66
	p.skin_wash = Pencil.W_SKIN_BRUNO
	p.trunks_wash = Pencil.W_CRIMSON
	p.band_wash = Pencil.W_NONE
	p.stripe_wash = Pencil.W_GOLD
	p.glove_wash = Pencil.W_GLOVE_BLACK
	p.cuff_wash = Pencil.W_GOLD
	p.hair_wash = Pencil.W_HAIR
	p.seed_v = 0.13
	return p

## Illustrated Bruno: proportions come from the approved art (measured pivots), motion from the same animator.
static func opponent_hybrid() -> CharacterParams:
	var p := opponent()
	p.style = "hybrid"
	p.scale = 1.06
	p.hy = {"torso_k": 1.0, "head_k": 0.74, "head_width": 205.0, "head_anchor": Vector2(0.0, -14.0), "head_center_up": 92.0,
		"head_follow": 0.8, "arm_k": 1.12, "glove_k": 1.0, "reach": 1.16, "shorts_k": 0.92, "shorts_dy": -10.0,
		"leg_k": 0.95, "hip_dx": 52.0, "hip_dy": 120.0, "crouch_px": 60.0, "bow_k": 1.0, "bow_mix": 0.35, "comfort": 0.55, "pole": Vector3(0.15, 0.8, 0.45), "persp": 900.0}
	p.guard_l = Vector2(-56.0, 34.0)
	p.guard_r = Vector2(60.0, 50.0)
	p.guard_bow_l = Vector2(-46.0, 98.0)
	p.guard_bow_r = Vector2(46.0, 94.0)
	p.block_l = Vector2(-46.0, -64.0)
	p.block_r = Vector2(46.0, -64.0)
	p.fall_lean = 1.32
	p.fall_root = Vector2(-70.0, 72.0)
	return p

## Illustrated Kid (seen from behind).
static func player_hybrid() -> CharacterParams:
	var p := player()
	p.style = "hybrid"
	p.scale = 1.0
	p.hy = {"torso_k": 1.0, "head_k": 0.74, "head_width": 170.0, "head_anchor": Vector2(0.0, -20.0), "head_center_up": 95.0,
		"head_follow": 0.8, "arm_k": 0.78, "glove_k": 0.92, "reach": 1.18, "shorts_k": 1.25, "shorts_dy": -14.0,
		"leg_k": 1.0, "hip_dx": 40.0, "hip_dy": 100.0, "crouch_px": 60.0, "bow_k": 1.0, "bow_mix": 0.35, "comfort": 0.82, "pole": Vector3(0.6, 0.7, 0.4), "persp": 520.0, "band_dy": -6.0, "knot_dx": 22.0, "knot_rot": 0.55}
	p.guard_l = Vector2(-96.0, -100.0)
	p.guard_r = Vector2(96.0, -100.0)
	p.guard_bow_l = Vector2(-70.0, 60.0)
	p.guard_bow_r = Vector2(70.0, 60.0)
	p.block_l = Vector2(-62.0, -150.0)
	p.block_r = Vector2(62.0, -150.0)
	return p

static func player() -> CharacterParams:
	var p := CharacterParams.new()
	p.id = "kid"
	p.display_name = "KID"
	p.front = false
	p.scale = 1.0
	p.shoulder_w = 312.0
	p.chest_w = 268.0
	p.waist_w = 176.0
	p.torso_h = 300.0
	p.hip_w = 205.0
	p.neck_w = 84.0
	p.neck_h = 30.0
	p.head_w = 158.0
	p.head_h = 170.0
	p.upper_arm = 150.0
	p.fore_arm = 138.0
	p.arm_r = 34.0
	p.forearm_r = 30.0
	p.glove_r = 56.0
	p.deltoid_r = 50.0
	p.thigh_r = 54.0
	p.muscle = 0.65
	p.belly = 0.0
	p.guard_l = Vector2(-124.0, -98.0)
	p.guard_r = Vector2(124.0, -98.0)
	p.guard_bow_l = Vector2(-34.0, 92.0)
	p.guard_bow_r = Vector2(34.0, 92.0)
	p.jaw = 0.4
	p.brow = 0.5
	p.cheek = 0.35
	p.nose = 0.4
	p.ear = 0.5
	p.eye_gap = 0.32
	p.eye_size = 0.5
	p.hair = "spiky"
	p.scars = []
	p.skin_tone = 0.24
	p.trunks_tone = 0.36
	p.glove_tone = 0.30
	p.band_tone = 0.06
	p.skin_wash = Pencil.W_SKIN_KID
	p.trunks_wash = Pencil.W_BLUE
	p.band_wash = Pencil.W_ROPE_WHITE
	p.glove_wash = Pencil.W_GLOVE_RED
	p.cuff_wash = Pencil.W_ROPE_WHITE
	p.hair_wash = Pencil.W_HAIR
	p.seed_v = 0.57
	p.block_l = Vector2(-58.0, -128.0)
	p.block_r = Vector2(58.0, -128.0)
	return p
