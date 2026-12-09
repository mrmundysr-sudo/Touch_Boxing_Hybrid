# Original (procedural) vs Hybrid (illustrated)

Same build, same frame, both renderers: `docs/screenshots/00_comparison.jpg`.

| | Original procedural (pencil) | Hybrid illustrated |
|---|---|---|
| Fighters | Vector shapes + GPU hatching | Approved illustrations, LBS-skinned arms, IK, expression heads |
| Faces | Procedural features | 5 painted expressions (Bruno), live portraits (both) |
| Arena | Procedural, baked once | Approved painting, animated crowd behind ropes, light, flashes |
| Effects | Line-drawn stars/rings | Effects-sheet art (bursts, sparks, dizzy frames, banners) |
| HUD | Paper and graphite | Bronze frames, display fonts, painted portraits, title card |
| Blood option | No | Full / Reduced |
| Gameplay rules, timing, AI | (baseline) | Unchanged; adds wind-up tell |
| Tests | 114 | 143 (114 original + 29 hybrid) |
| APK (debug, arm64) | 28.4 MB | 31.3 MB |
| Draw calls / frame * | ~2,345 | ~240 |
| Primitives / frame * | ~42,000 | ~8,300 |
| Texture memory * | 33 MB | 25 MB |
| Illustrated fighter CPU | - | 0.73 ms per fighter per frame (i5-3470S) |

\* Measured in this repository with `TB_PERF=1` on desktop Linux, software OpenGL (llvmpipe) under Xvfb,
1280x720, 900 frames of a bot-played fight. Frame times under llvmpipe (~49 ms illustrated vs ~113 ms pencil)
reflect CPU rasterisation, not phone GPU performance; the relative draw-call / primitive reduction is what
transfers. **No physical-device measurement has been made.**
