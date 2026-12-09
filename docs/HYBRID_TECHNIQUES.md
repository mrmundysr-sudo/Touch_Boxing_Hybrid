# Hybrid illustration + procedural techniques (reusable)

Everything below is engine-generic GDScript / Python with no Touch Boxing rules in it, so it can be lifted into
other Mundy Morning Studios games. Files: `tools/art/build_hybrid_assets.py`, `src/hybrid/*`,
`shaders/fighter.gdshader`, `shaders/multiply_overlay.gdshader`, `shaders/arena_crowd.gdshader`.

## 1. Art pipeline (offline, `tools/art/build_hybrid_assets.py`)
Concept sheets are not sprite sheets: parts sit on a painted haze with soft alpha, cells are not uniform.
- **Clean cut-out**: smoothstep the sheet alpha, keep the main connected component, then **defringe**: every
  semi-transparent edge pixel takes the colour of the nearest solid pixel (distance-transform indices). This
  removes the coloured halo the art was painted on without eroding ink outlines.
- **Measured pivots**: every pivot is measured from the part's own mask (neck = where the neck widens into the
  traps, waist = bottom centre, glove centre / cuff from colour classification). No hand-typed coordinates.
- **Limb centre lines**: skeletonise the arm mask, route the shortest skeleton path shoulder -> wrist, smooth,
  resample (48 samples) and measure half-widths along the normal. Wrist bands are found by colour; everything
  beyond the band is removed (the glove is its own sprite). The shoulder dome above the joint is kept as a "cap".
- **Paper overlays -> multiply textures**: bruises painted on paper become `pixel / paper colour`, vignetted,
  and are blended with `blend_mul` so they darken skin like real pigment.
- **Layered background**: ropes/posts/canvas are cut geometrically from the painting into an overlay; a crowd
  weight mask gates animation; the crowd layer gets a slight depth-of-field blur so fighters pop.
- Output: PNG parts + `src/hybrid/hybrid_manifest.gd` (a const Dictionary, so it is always exported).
  Imports use lossy WebP (q 0.82-0.9): ~2 MB of art in the APK.

## 2. Linear-blend skinned limbs (`SkinnedStrip.draw_limb`)
A grid mesh (10x22, empty cells culled by sampling the texture alpha) covers the limb texture. Each vertex is
stored in the local frame of the upper bone (joint->elbow) and of the lower bone (elbow->wrist), measured on the
art, with a soft weight across the elbow bisector. At runtime both bones are rotated/stretched onto the live
chain and each vertex is the weighted blend. Result: the drawing keeps its own curvature, tattoos and shading;
the elbow bends smoothly; limbs can never separate. Thickness can swell toward the wrist for perspective.
(Earlier attempts kept for the record: one continuous bent strip smears the outline at sharp bends; two rigid
straight segments shear curved art. LBS solved both.)

## 3. Pseudo-3D two-bone IK (`SkinnedStrip.ik3`)
A 2D target gets a depth `z` chosen so the arm keeps a comfortable bend (`comfort` x full length): gloves held in
front of the chest come toward the camera instead of folding the arm flat. Solved in 3D with a pole vector
(animator's 2D elbow "bow" blended in), projected orthographically; perspective widens the forearm. Raised gloves
(blocking) automatically get more depth. Reach is clamped to ~1.16-1.18x so arms never look rubbery
(regression-tested).

## 4. Grid warp (`SkinnedStrip.draw_grid`)
Any texture drawn as a 6x7 mesh through a Callable warp: torsos lean about the waist, squash in a duck, expand
the ribcage with the breath and twist the shoulders.

## 5. Expression selection + cross-fade (`HybridRenderer._wanted_expression`, `HudArt.portrait_expr`)
Discrete painted expressions are picked from live state (act, phase, hit flash, wear, fatigue, blood setting)
with a minimum hold time and a 0.1 s cross-fade; pain states switch immediately. Reduced blood maps every
bloodied variant to a clean one.

## 6. Fighter shading (`shaders/fighter.gdshader`)
Two texture taps: rim light from alpha falloff above each texel (warm overhead lamps), hit flash, sweat sheen
(lifts highlights with fatigue), pain flush. Works for sprites and RenderingServer triangle arrays alike.

## 7. Living painted background (`shaders/arena_crowd.gdshader`, `HybridArena`)
Smooth noise displacement gated by the crowd mask (idle sway), per-cell bounce scaled by crowd energy (cheers),
value push-back (darker, slightly desaturated). Ring overlay on top keeps ropes rigid. Cover-fit to any aspect
ratio with overscan for camera shake.

## 8. Validation tools
- `tools/preview.tscn` (`PREV_ACT`, `PREV_STYLE`, `PREV_WEAR`, `PREV_BLOOD`, `TB_DEBUG_RIG=1`, `TB_DEBUG_WIRE=1`)
  for pose-by-pose rig inspection with skeleton / mesh wireframe overlays.
- `main.gd` dev switches: `TB_BOT=skilled|weak|masher`, `TB_SPEED`, `TB_ART`, `TB_BLOOD=reduced`,
  `TB_WIN=2400x1080`, `TB_SHOTS=60,240 TB_SHOT_DIR=...`, `TB_PAUSE_AT`, `TB_TITLE=1`, `TB_PERF=1`.
- `tools/smoke_run.sh`: full fast-forwarded fights in both art styles, fails on any script error.
