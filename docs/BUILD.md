# Build, test and release

## CI (authoritative)
`.github/workflows/android.yml` runs on every push to `main`: installs Godot 4.7.2 + Android templates
(cached), stamps the commit into `src/build_info.gd` (shown in the pause menu), imports, runs
`tests/run_tests.gd`, runs `tools/smoke_run.sh` (full fights in both art styles), exports the debug APK, verifies
the signature and manifest, uploads the artifact, and publishes a pre-release `hybrid-<sha7>` whose notes carry
the commit and the APK's sha256. Signing uses the `ANDROID_DEBUG_KEYSTORE_B64` secret so successive builds can
be installed over each other.

## Local
```bash
godot --headless --import
godot --headless --audio-driver Dummy --path . -s tests/run_tests.gd [-- --write-report]
tools/smoke_run.sh godot
GODOT_ANDROID_KEYSTORE_DEBUG_PATH=... GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey \
GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android godot --headless --export-debug Android build/TouchBoxingHybrid.apk
```
Package `studio.mundymorning.touchboxing.hybrid` (installs alongside the original), version 0.2.0-hybrid,
arm64-v8a, GL Compatibility (also the path for a future iOS export).

## Regenerating the art
```bash
python3 tools/art/build_hybrid_assets.py <extracted Touch_Boxing_Hybrid_Asset_Pack_v1 dir> [--debug <dir>]
```
Needs numpy, scipy, scikit-image, pillow. Reassemble the pack from `.touch-uploads/<sha256>/*` (concatenate the
chunks in order; sha256 is in the `.touchmanifest`).
