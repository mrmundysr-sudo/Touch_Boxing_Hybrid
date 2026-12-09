class_name HybridAssets
extends RefCounted
## Texture cache + typed accessors over the generated HybridManifest (measured pivots, skinned strips).
## Reusable: any game that runs tools/art/build_hybrid_assets.py gets the same API.

static var _tex: Dictionary = {}

static func tex(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) as Texture2D
	return _tex[path]

static func part(name: String) -> Dictionary:
	return HybridManifest.DATA.parts.get(name, {})

static func strip(name: String) -> Dictionary:
	return HybridManifest.DATA.strips.get(name, {})

static func head(who: String, expr: String) -> Dictionary:
	return HybridManifest.DATA.heads.get(who, {}).get(expr, {})

static func fx(name: String) -> Dictionary:
	return HybridManifest.DATA.fx.get(name, {})

static func fx_tex(name: String) -> Texture2D:
	var d := fx(name)
	return tex(d.tex) if not d.is_empty() else null

static func portrait(who: String, expr: String) -> Texture2D:
	var p: String = HybridManifest.DATA.portraits.get(who, {}).get(expr, "")
	return tex(p) if p != "" else null

static func arena() -> Dictionary:
	return HybridManifest.DATA.arena

static func pivot(part_name: String, pivot_name: String) -> Vector2:
	var p: Array = part(part_name).pivots[pivot_name]
	return Vector2(p[0], p[1])

## Draw a texture so that its pixel `pivot` lands on `pos`, rotated and scaled about that pivot.
static func draw_pivoted(ci: CanvasItem, t: Texture2D, pivot: Vector2, pos: Vector2, rot: float, scl: Vector2, col: Color = Color.WHITE) -> void:
	ci.draw_set_transform(pos, rot, scl)
	ci.draw_texture(t, -pivot, col)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
