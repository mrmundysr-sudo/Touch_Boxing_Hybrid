# Touch Boxing Hybrid

An experimental fork of **Touch Boxing** (Mundy Morning Studios) that combines the approved illustrated artwork
with the original game's procedural animation, combat and AI. Godot 4.7, GDScript, GL Compatibility, Android.

![original vs hybrid](docs/screenshots/00_comparison.jpg)

The original repository (`mrmundysr-sudo/Touch_Boxing`) is untouched; this repository started from its working
build (`a6de061`) and the first commit here is that baseline, unmodified.

## What is hybrid about it
- **Fighters**: illustrated parts (torso, expression heads, gloves, shorts, legs, the Kid's hair/headband)
  cut from the concept sheets by an automated pipeline, driven by the *same* procedural animator as the pencil
  version. Arms are **linear-blend skinned meshes** on a **pseudo-3D two-bone IK** chain, so they bend and
  foreshorten without seams or detached limbs. Torsos are grid-warped for breathing, twist and lean.
- **Faces**: Bruno's five painted expressions are chosen live from combat state (confident / focused /
  angry when attacking / hurt / stunned) and cross-faded; HUD portraits do the same for both fighters.
- **Damage & fatigue**: bruise / scrape / blood art multiplied onto the hit regions tracked by
  `VisualCondition`; stamina drives breathing, posture, sweat sheen and droplets. **Reduced-blood** option.
- **Arena**: the painted ring, split into a crowd layer (animated by a displacement shader, surges on big
  moments) and a ring overlay so spectators move *behind* the ropes; lamp bloom, dust in the light shafts,
  camera flashes, contact shadows.
- **Effects & UI**: impact bursts, block sparks, dizzy-star frames, dust, comic banners (FIGHT!, KNOCKOUT!,
  Counter!, Combo!) from the effects sheet; bronze-framed HUD, title card, pause menu, result screen.
- **Gameplay**: unchanged rules/timing/AI (all original tests still pass) plus a readable wind-up tell on
  Bruno's punches (warm glow, red + "!" for the haymaker).
- **Fallback**: Pause → ART STYLE switches back to the original procedural pencil renderer.

## Docs
- [Hybrid techniques (reusable)](docs/HYBRID_TECHNIQUES.md) · [Comparison & measurements](docs/COMPARISON.md)
- [Build / CI](docs/BUILD.md) · [Controls](docs/CONTROLS.md) · [Architecture](docs/ARCHITECTURE.md)
- [Test results](docs/TEST_RESULTS.md) · [Known limitations](docs/LIMITATIONS.md)

## Art source
The approved asset pack is stored in `.touch-uploads/` (chunked zip, manifest
`Touch_Boxing_Hybrid_Asset_Pack_v1.zip.touchmanifest`). `tools/art/build_hybrid_assets.py` regenerates every
runtime asset in `assets/hybrid/` and the rig manifest `src/hybrid/hybrid_manifest.gd` from it. Source sheets are
not exported into the APK. Fonts: Bangers and Oswald (SIL OFL, licences in `assets/fonts/`).
