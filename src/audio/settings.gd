class_name GameSettings
extends RefCounted
## Tiny persisted settings (independent volumes + haptics). Stored in user://settings.cfg.
static var sfx: float = 0.9
static var crowd: float = 0.6
static var haptics: bool = true
const PATH := "user://settings.cfg"

static func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		sfx = float(cf.get_value("audio", "sfx", sfx))
		crowd = float(cf.get_value("audio", "crowd", crowd))
		haptics = bool(cf.get_value("input", "haptics", haptics))

static func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "sfx", sfx)
	cf.set_value("audio", "crowd", crowd)
	cf.set_value("input", "haptics", haptics)
	cf.save(PATH)
