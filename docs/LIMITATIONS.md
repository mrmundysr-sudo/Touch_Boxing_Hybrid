# Known limitations

- **Not tested on a physical device.** Everything was validated on desktop Linux: headless unit/regression tests,
  bot-played full fights, screenshots under software OpenGL (llvmpipe/Xvfb) at 16:9, 20:9, 16:10 and 4:3, and
  APK build + signature/manifest verification in GitHub Actions. Touch latency, frame pacing, haptics and audio on
  real Android hardware are unmeasured. iOS is not built.
- The concept sheets are AI-style illustrations at modest resolution; on large phones the fighters are drawn at
  roughly 1.5-2x their source size, so fine detail is softer than in the source sheets.
- Bruno's arms are rigged from a single drawn arm per side. Extreme poses (high block, haymaker) foreshorten
  convincingly but are still a 2D approximation; some elbow stretch (bounded to <25%) is visible in fast frames.
- The Kid is seen only from behind: no rear-view expressions exist in the art, so his face appears only in the
  HUD portrait; his body damage is bruise overlays on the back.
- Crowd animation is a displacement field over the painting (sway / surge), not individually animated
  spectators; the crowd sheet's reaction frames and signs are not used.
- When the player is knocked down he drops out of frame (first-person framing), as in the original.
- Audio is the original procedural set (no new sounds); haptics unchanged.
- The HUD mockup's on-screen buttons/joystick were treated as styling only; controls remain the original gesture
  scheme (tap / swipe / hold).
- Debug-signed APK only (dedicated debug keystore stored as a GitHub Actions secret).
