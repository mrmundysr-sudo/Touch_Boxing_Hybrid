# Control module

Controls are **provisional and fully removable**. Every input module extends `ActionSource`
(`src/input/action_source.gd`) and emits one signal:

```gdscript
signal game_action(action: Dictionary)   # {type, side, pressed[, speed, feint]}  -- see GameAction.make()
```

`GameAction.Type`: `JAB, HOOK, UPPERCUT, SPECIAL, DODGE, DUCK, GUARD, STEP_BACK, REMATCH`.
`GameAction.Side`: `LEFT=-1, NONE=0, RIGHT=1` (screen space). Combat never sees touches or keys.
`main.gd` connects each source to `CombatSystem.submit_action(0, action)`; delete a line there (and the
file) to remove a module. The only data flowing back is an optional `set_hint({enabled, special_ready})`.

## Touch (`src/input/touch_controls.gd`, logic in `gesture_recognizer.gd`)

| Gesture | Action |
|---|---|
| Tap a glove | Jab (that side) |
| Swipe inward from a glove | Hook |
| Swipe up from a glove | Uppercut |
| Swipe left/right outside the gloves | Dodge (away from the punching glove) |
| Swipe down outside the gloves | Duck |
| Hold both gloves | Block |
| Swipe up while both gloves are held | Special power punch (charges while held) |

`GestureRecognizer` is pure logic (no nodes) and is unit tested.

## Keyboard (`src/input/keyboard_controls.gd`, development)

A/D jab L/R · Q/E hook L/R · Z/C uppercut L/R · Left/Right dodge · Down duck · Space or S block ·
Up/W special · R/Enter rematch.
