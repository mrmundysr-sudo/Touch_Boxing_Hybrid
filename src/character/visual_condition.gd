class_name VisualCondition
extends RefCounted
## Reusable system that turns HEALTH and STAMINA into visible character state.
## Health and fatigue are separate channels:
##   wear    (from health)  -> cross-hatch density, darkening, bruises, swelling, grimace, flinchy guard
##   fatigue (from stamina) -> breathing rate/depth, drooping shoulders, lowered gloves, wobble, heavy lids, sweat
## Everything is smoothed: damage appears fast, heals slowly; tiredness builds fast, recovers gradually.
## Local damage regions remember WHERE the fighter was hit and fade when health is restored.
##
## Inputs : update(dt, health01, stamina01) ; register_hit(zone, side, power)
## Outputs: plain float properties read by animator + renderer (no drawing here).

const REGIONS := ["brow_l", "brow_r", "eye_l", "eye_r", "cheek_l", "cheek_r", "nose", "lip", "chin",
	"ear_l", "ear_r", "chest", "belly", "rib_l", "rib_r", "shoulder_l", "shoulder_r", "back"]

var wear: float = 0.0
var fatigue: float = 0.0
var regions: Dictionary = {}
var breath_phase: float = 0.0
var breath_rate: float = 0.5           # Hz
var breath_amp: float = 0.2
var sweat: float = 0.0
var distress: float = 0.0              # facial pain 0..1
var exhaustion: float = 0.0            # facial tiredness 0..1
var struggling: float = 0.0            # near-defeat balance loss 0..1
var _health: float = 1.0
var _stamina: float = 1.0
var _prev_health: float = 1.0
var _rng := RandomNumberGenerator.new()

func _init(seed_v: int = 1) -> void:
	_rng.seed = seed_v
	reset()

func reset() -> void:
	wear = 0.0
	fatigue = 0.0
	sweat = 0.0
	_health = 1.0
	_stamina = 1.0
	_prev_health = 1.0
	regions.clear()
	for r in REGIONS:
		regions[r] = 0.0

func update(dt: float, health01: float, stamina01: float) -> void:
	_health = health01
	_stamina = stamina01
	var target_wear := 1.0 - health01
	var rate := 2.4 if target_wear > wear else 0.18          # damage shows fast, heals slowly
	wear = move_toward(wear, target_wear, rate * dt)
	var target_fat := 1.0 - stamina01
	var frate := 1.6 if target_fat > fatigue else 0.55
	fatigue = move_toward(fatigue, target_fat, frate * dt)
	# healing: when health rises, bruises fade proportionally
	if health01 > _prev_health + 0.0005:
		var heal := (health01 - _prev_health) / maxf(0.05, 1.0 - _prev_health)
		var k := clampf(1.0 - heal * 1.6, 0.0, 1.0)
		for r in REGIONS:
			regions[r] *= k
	_prev_health = health01
	# slow natural fade of bruise intensity toward what the overall wear justifies
	for r in REGIONS:
		var cap := clampf(wear * 1.5 + 0.12, 0.0, 1.0)
		if regions[r] > cap:
			regions[r] = move_toward(regions[r], cap, 0.06 * dt)
	var f2 := fatigue * fatigue
	breath_rate = lerpf(0.32, 1.35, fatigue)
	breath_amp = lerpf(0.22, 1.0, fatigue)
	breath_phase += dt * breath_rate * TAU
	sweat = move_toward(sweat, clampf((fatigue - 0.25) * 1.6, 0.0, 1.0), 0.4 * dt)
	distress = clampf((wear - 0.12) * 1.25, 0.0, 1.0)
	exhaustion = clampf((fatigue - 0.15) * 1.2, 0.0, 1.0)
	struggling = clampf(maxf((wear - 0.62) * 2.6, (fatigue - 0.78) * 4.0), 0.0, 1.0)
	_stamina = stamina01
	if f2 < 0.0:
		pass

## zone: 0 jab/straight, 1 hook, 2 uppercut, 3 special.  side: -1/+1 = screen side of the attacker's glove.
func register_hit(zone: int, side: int, power: float, front_facing: bool) -> void:
	var amt := clampf(power * 0.22, 0.05, 0.5)
	var sl := "l" if side < 0 else "r"
	var so := "r" if side < 0 else "l"
	if front_facing:
		match zone:
			0:
				_add("nose", amt * 0.6)
				_add("eye_" + sl, amt)
				_add("brow_" + sl, amt * 0.5)
			1:
				_add("cheek_" + sl, amt)
				_add("ear_" + sl, amt * 0.7)
				_add("eye_" + sl, amt * 0.4)
			2:
				_add("chin", amt)
				_add("lip", amt * 0.8)
				_add("belly", amt * 0.6)
				_add("rib_" + so, amt * 0.4)
			_:
				for r in ["cheek_l", "cheek_r", "eye_l", "eye_r", "lip", "chest", "nose"]:
					_add(r, amt * 0.6)
	else:
		_add("cheek_" + sl, amt)
		_add("ear_" + sl, amt * 0.8)
		_add("shoulder_" + sl, amt * 0.6)
		if zone >= 2:
			_add("back", amt * 0.7)
		_add("brow_" + sl, amt * 0.4)

func _add(region: String, amt: float) -> void:
	if regions.has(region):
		regions[region] = clampf(regions[region] + amt * (1.0 - regions[region] * 0.5), 0.0, 1.0)

func region(name: String) -> float:
	return regions.get(name, 0.0) * clampf(wear * 6.0 + 0.2, 0.0, 1.0)

## Hatch tone offset for large areas.
func tone_add() -> float:
	return wear * 0.30 + fatigue * 0.05
