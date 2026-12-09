class_name Haptics
extends RefCounted
## Thin wrapper so presentation code never touches Input.vibrate_handheld directly. No-op on desktop.
static func pulse(ms: int, amplitude: float = 0.5) -> void:
	if GameSettings.haptics:
		Input.vibrate_handheld(ms, clampf(amplitude, 0.0, 1.0))
