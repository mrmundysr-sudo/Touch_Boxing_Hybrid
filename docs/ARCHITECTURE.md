# Architecture

`main.gd` is the composition root; modules talk only through the interfaces below.

| Module | Path | Interface |
|---|---|---|
| Actions | `src/core/game_action.gd` | `GameAction.make(type, side, pressed)` dictionaries |
| Input | `src/input/*` | `ActionSource.game_action` signal; `set_hint()` back. Touch = `GestureRecognizer` (pure logic) + `TouchControls` (drawing) |
| Combat | `src/combat/*` | `CombatSystem.submit_action(fid, action)`, `step(dt)`, `snapshot(fid)`, signals `punch_result`, `defended`, `knocked_down`, `got_up`, `special_ready`. Data in `MoveSet` |
| AI | `src/ai/opponent_ai.gd` | Reads combat state, emits the same GameActions as a player |
| Match | `src/match/match_manager.gd` | Rounds, clock, count, decision, rematch; signals `banner`, `state_changed`, `match_finished` |
| Characters | `src/character/*` | `CharacterParams` (procedural description) -> `CharacterAnimator` (snapshot -> `CharacterPose`) -> `CharacterRenderer`. `CharacterView` bundles them |
| Damage/fatigue | `src/character/visual_condition.gd` | `update(dt, health01, stamina01)`, `register_hit()`; independent wear and fatigue, fades on recovery. Read by renderer, face and HUD portraits |
| Pencil look | `src/render/pencil.gd`, `shaders/pencil.gdshader` | GPU hatching in part-local space, jittered "boiling" outlines |
| Environment | `src/render/environment_renderer.gd` (+ `light_glow`, `crowd_fans`) | Baked once, animated overlays, `cheer()` |
| FX | `src/render/impact_fx.gd` | `impact`, `block`, `dust`, `swoosh`, `callout`, `set_dizzy` |
| Camera | `src/camera/camera_rig.gd` | `shake`, `kick_zoom`, `follow`, `push_in`; outputs a Transform2D |
| Audio/haptics | `src/audio/*` | Procedurally synthesized sounds, SFX/crowd buses and volumes, `Haptics.pulse` |
| HUD | `src/ui/hud.gd` | Meters, portraits, clock, banners, result/rematch, settings |

Combat is a fixed-step phase machine (start / active / recover). Defence rules: duck beats jabs and hooks,
dodge (away from the punching glove) beats jabs, uppercuts and haymakers, hooks are beaten only by ducking.
Punches differ in startup, reach, damage, stamina cost and recovery (`MoveSet`).

## Hybrid (illustrated) layer
| Module | Path | Interface |
|---|---|---|
| Rig manifest | `src/hybrid/hybrid_manifest.gd` (generated) | measured pivots, limb centre lines, heads, fx, arena |
| Assets | `src/hybrid/hybrid_assets.gd` | texture cache + typed accessors |
| Mesh deformation | `src/hybrid/skinned_strip.gd` | `draw_limb` (LBS), `draw_grid`, `ik3`, `ik2` |
| Fighter | `src/hybrid/hybrid_renderer.gd` | extends `CharacterRenderer`; same pose/condition inputs; `hit()`, `snap` |
| Arena | `src/hybrid/hybrid_arena.gd` | drop-in for `EnvironmentRenderer` (`build`, `cheer`) |
| HUD skin | `src/ui/hud_art.gd` | portraits, meters, banners, buttons |
`CharacterView` picks `HybridRenderer` when `CharacterParams.style == "hybrid"`; `main.gd` picks the arena and
params from `GameSettings.art_style`. Combat, AI, match flow and input are shared and unchanged.
