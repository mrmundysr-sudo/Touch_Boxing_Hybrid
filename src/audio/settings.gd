class_name GameSettings
extends RefCounted
## Tiny persisted settings (independent volumes, haptics, blood level, art style). Stored in user://settings.cfg.
static var sfx: float = 0.9
static var crowd: float = 0.6
static var haptics: bool = true
static var blood_full: bool = true            # false = reduced blood: bruises/swelling only, no blood art
static var art_style: String = "illustrated"  # "illustrated" (hybrid art) | "pencil" (original procedural renderer)
const PATH := "user://settings.cfg"

static func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		sfx = float(cf.get_value("audio", "sfx", sfx))
		crowd = float(cf.get_value("audio", "crowd", crowd))
		haptics = bool(cf.get_value("input", "haptics", haptics))
		blood_full = bool(cf.get_value("video", "blood_full", blood_full))
		art_style = str(cf.get_value("video", "art_style", art_style))
	if OS.get_environment("TB_ART") in ["pencil", "illustrated"]:      # dev/validation: force a renderer
		art_style = OS.get_environment("TB_ART")
	if OS.get_environment("TB_BLOOD") == "reduced":
		blood_full = false

static func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "sfx", sfx)
	cf.set_value("audio", "crowd", crowd)
	cf.set_value("input", "haptics", haptics)
	cf.set_value("video", "blood_full", blood_full)
	cf.set_value("video", "art_style", art_style)
	cf.save(PATH)

static func illustrated() -> bool:
	return art_style == "illustrated"
