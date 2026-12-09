class_name Fighter
extends RefCounted
## Pure data + tiny helpers for one fighter's combat state. No rendering, no input.

enum Act { NONE, PUNCH, DODGE, DUCK, BLOCK, STUN, STAGGER, DOWN, GETUP, WIN, LOSE }
enum Phase { START, ACTIVE, RECOVER }

var id: int
var profile: Dictionary
var max_health: float
var max_stamina: float
var health: float
var stamina: float
var special: float = 0.0
var knockdowns: int = 0
var act: int = Act.NONE
var phase: int = Phase.START
var t: float = 0.0                        # time inside current act/phase
var dur: Array = [0.0, 0.0, 0.0]          # start / active / recover durations
var move: Dictionary = {}
var move_type: int = -1
var side: int = 0
var dodge_dir: int = 0
var power_factor: float = 1.0
var guard_held: bool = false
var retreating: bool = false
var buffered: Dictionary = {}
var buffered_age: float = 0.0
var since_spend: float = 99.0
var feint: bool = false
var feint_at: float = 0.55
var impact_done: bool = false
var ko: bool = false
var stun_dur: float = 0.0
var action_serial: int = 0                # increments on every new action (lets observers detect starts)
var last_hit: Dictionary = {"t_since": 99.0, "dir": 0, "power": 0.0, "kind": "", "zone": 0}
var stats: Dictionary = {}
var combo_hits: int = 0                   # consecutive hits taken (damage scaling / anti stun-lock)
var combo_t: float = 0.0
var armor_t: float = 0.0                  # combo-break armor: no interrupts while > 0

func _init(p: Dictionary, fid: int) -> void:
	id = fid
	profile = p
	max_health = p.max_health
	max_stamina = p.max_stamina
	reset_stats()
	health = max_health
	stamina = max_stamina

func reset_stats() -> void:
	stats = {"damage_dealt": 0.0, "hits": 0, "blocked": 0, "evades": 0, "counters": 0, "thrown": 0, "knockdowns_scored": 0}

func is_incapacitated() -> bool:
	return act == Act.DOWN or act == Act.GETUP or act == Act.WIN or act == Act.LOSE

func is_idle() -> bool:
	return act == Act.NONE or act == Act.BLOCK

func health01() -> float:
	return clampf(health / max_health, 0.0, 1.0)

func stamina01() -> float:
	return clampf(stamina / max_stamina, 0.0, 1.0)

## Everything the presentation layer (animator, HUD, audio) is allowed to know.
func snapshot() -> Dictionary:
	var total: float = dur[0] + dur[1] + dur[2]
	return {
		"id": id, "act": act, "phase": phase, "t": t, "dur": dur, "move_type": move_type, "side": side,
		"dodge_dir": dodge_dir, "health01": health01(), "stamina01": stamina01(), "special01": special / 100.0,
		"retreating": retreating, "guard_held": guard_held, "feint": feint, "feint_at": feint_at,
		"knockdowns": knockdowns, "ko": ko, "stun_dur": stun_dur, "last_hit": last_hit,
		"total": total, "serial": action_serial, "combo": combo_hits, "armored": armor_t > 0.0,
	}
