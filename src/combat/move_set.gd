class_name MoveSet
extends RefCounted
## Data-only fighter profiles: move timings, damage, stamina and defence windows.
## Combat code never hard-codes numbers; a new fighter is a new profile dictionary.
## Times are seconds. damage is in health points (max_health is per profile).
## reach is compared with CombatSystem.distance (a punch lands if reach - distance >= RANGE_MIN).
## evade_dodge / evade_duck: which defensive moves fully avoid the punch.
## power vs armor: a hit interrupts a windup only if power > the victim's move armor.

const T := GameAction.Type

static func player_profile() -> Dictionary:
	return {
		"id": "kid", "name": "KID",
		"max_health": 100.0, "max_stamina": 100.0,
		"regen": 16.0, "regen_delay": 0.45, "block_drain": 2.0, "getup_health": 0.40, "guard_raise": 0.07,
		"side_mods": {-1: {"t": 0.94, "d": 0.92}, 1: {"t": 1.08, "d": 1.18}},
		"dodge": {"start": 0.03, "active": 0.30, "recover": 0.20, "stamina": 5.0},
		"duck": {"start": 0.04, "active": 0.36, "recover": 0.20, "stamina": 4.0},
		"moves": {
			T.JAB: {"startup": 0.08, "active": 0.05, "recover": 0.15, "damage": 3.4, "stamina": 3.5, "power": 1.0, "armor": 0.0,
				"reach": 1.0, "evade_dodge": true, "evade_duck": true, "block_mult": 0.12, "special_gain": 3.0, "stun": 0.20},
			T.HOOK: {"startup": 0.17, "active": 0.06, "recover": 0.27, "damage": 7.5, "stamina": 8.0, "power": 2.0, "armor": 0.5,
				"reach": 0.72, "evade_dodge": false, "evade_duck": true, "block_mult": 0.40, "special_gain": 6.0, "stun": 0.38},
			T.UPPERCUT: {"startup": 0.21, "active": 0.06, "recover": 0.30, "damage": 9.5, "stamina": 10.0, "power": 3.0, "armor": 0.5,
				"reach": 0.55, "evade_dodge": true, "evade_duck": false, "block_mult": 0.50, "special_gain": 7.0, "stun": 0.45},
			T.SPECIAL: {"startup": 0.38, "active": 0.08, "recover": 0.62, "damage": 30.0, "stamina": 12.0, "power": 5.0, "armor": 3.0,
				"reach": 0.85, "evade_dodge": true, "evade_duck": false, "block_mult": 0.55, "special_gain": 0.0, "stun": 1.0, "needs_charge": true},
		},
	}

## "BRUNO BLADE": slow, heavy, readable. Windups are long and unmistakable; recoveries are long too.
static func opponent_profile() -> Dictionary:
	return {
		"id": "bruno", "name": "BRUNO BLADE",
		"max_health": 300.0, "max_stamina": 100.0,
		"regen": 8.5, "regen_delay": 0.7, "block_drain": 1.5, "getup_health": 0.30, "guard_raise": 0.10,
		"side_mods": {-1: {"t": 1.0, "d": 1.15}, 1: {"t": 1.0, "d": 1.0}},
		"dodge": {"start": 0.04, "active": 0.30, "recover": 0.24, "stamina": 5.0},
		"duck": {"start": 0.05, "active": 0.38, "recover": 0.26, "stamina": 5.0},
		"moves": {
			T.JAB: {"startup": 0.50, "active": 0.07, "recover": 0.34, "damage": 5.5, "stamina": 4.0, "power": 1.0, "armor": 1.0,
				"reach": 1.0, "evade_dodge": true, "evade_duck": true, "block_mult": 0.12, "special_gain": 0.0, "stun": 0.22},
			T.HOOK: {"startup": 0.66, "active": 0.07, "recover": 0.52, "damage": 11.0, "stamina": 10.0, "power": 2.0, "armor": 2.0,
				"reach": 0.72, "evade_dodge": false, "evade_duck": true, "block_mult": 0.35, "special_gain": 0.0, "stun": 0.40},
			T.UPPERCUT: {"startup": 0.72, "active": 0.07, "recover": 0.52, "damage": 13.5, "stamina": 12.0, "power": 3.0, "armor": 2.5,
				"reach": 0.55, "evade_dodge": true, "evade_duck": false, "block_mult": 0.45, "special_gain": 0.0, "stun": 0.45},
			T.SPECIAL: {"startup": 1.05, "active": 0.10, "recover": 1.00, "damage": 30.0, "stamina": 22.0, "power": 5.0, "armor": 4.0,
				"reach": 0.85, "evade_dodge": true, "evade_duck": false, "block_mult": 0.60, "special_gain": 0.0, "stun": 1.1},
		},
	}
